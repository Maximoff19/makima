import AVFoundation
import Combine
import SwiftUI

/// Records the microphone as 16 kHz mono 16-bit PCM and publishes live levels for the waveform.
@MainActor
final class AudioRecorder: ObservableObject {
    static let levelCount = 72

    /// Normalized (0...1) levels, oldest first; the newest value is appended at the end.
    @Published private(set) var levels: [CGFloat] = Array(repeating: 0, count: levelCount)
    @Published private(set) var isRecording = false

    private var engine: AVAudioEngine?
    private var sink: AudioCaptureSink?
    private var smoothedLevel: CGFloat = 0
    /// In a call the audio session outlives each recording, so other apps' audio stays paused
    /// between turns and Makima can speak through the same route.
    private let isInCall: Bool

    init(isInCall: Bool = false) {
        self.isInCall = isInCall
    }

    enum RecorderError: LocalizedError {
        case permissionDenied
        case noInput

        var errorDescription: String? {
            switch self {
            case .permissionDenied:
                return "Makima no tiene acceso al micrófono. Activalo en Ajustes para dictar."
            case .noInput:
                return "No se encontró un micrófono disponible."
            }
        }
    }

    /// Asks for the microphone and activates the audio session.
    func prepare() async throws {
        guard await AVAudioApplication.requestRecordPermission() else { throw RecorderError.permissionDenied }
        try Task.checkCancellation()
        let session = AVAudioSession.sharedInstance()
        let options: AVAudioSession.CategoryOptions = isInCall ? [.defaultToSpeaker, .allowBluetoothHFP] : [.defaultToSpeaker]
        try session.setCategory(.playAndRecord, mode: .default, options: options)
        try session.setActive(true)
    }

    func start() async throws {
        guard !isRecording else { return }
        if !isMicrophoneOn {
            try await prepare()
            try turnOnMicrophone()
        }
        smoothedLevel = 0
        levels = Array(repeating: 0, count: Self.levelCount)
        sink?.beginCapture()
        isRecording = true
    }

    /// False also when iOS stopped the engine, as it does when headphones connect.
    var isMicrophoneOn: Bool { engine?.isRunning == true }

    /// Starts the engine without recording. Calls do it while the app is on screen, because iOS
    /// may refuse to start the microphone from the background.
    func turnOnMicrophone() throws {
        turnOffMicrophone()
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0,
              let sink = AudioCaptureSink(inputFormat: format, onLevel: { [weak self] level in
                  Task { @MainActor [weak self] in self?.push(level) }
              }) else {
            releaseSession()
            throw RecorderError.noInput
        }
        sink.install(on: input, format: format)
        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            releaseSession()
            throw error
        }
        self.engine = engine
        self.sink = sink
    }

    func turnOffMicrophone() {
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        sink = nil
        isRecording = false
    }

    /// Stops recording and returns the WAV file data, or nil when nothing usable was captured.
    /// In a call the engine stays on for the next turn and what it hears is thrown away.
    @discardableResult
    func stop() -> Data? {
        guard isRecording else { return nil }
        let wav = sink?.endCapture(minimumDuration: 0.35)
        isRecording = false
        if !isInCall {
            turnOffMicrophone()
            releaseSession()
        }
        return wav
    }

    func cancel() {
        stop()
    }

    /// Gives the audio back to other apps once the call is over.
    func endCall() {
        turnOffMicrophone()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func releaseSession() {
        guard !isInCall else { return }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func push(_ level: Float) {
        guard isRecording else { return }
        let target = CGFloat(level)
        // Rise fast, fall a little slower so the bars feel alive but not jittery.
        smoothedLevel = target > smoothedLevel ? target * 0.8 + smoothedLevel * 0.2 : target * 0.55 + smoothedLevel * 0.45
        levels.removeFirst()
        levels.append(smoothedLevel)
    }
}

/// Runs on the audio render thread: converts tap buffers to 16 kHz mono Int16 PCM and
/// reports a normalized level roughly every 50 ms.
nonisolated final class AudioCaptureSink: @unchecked Sendable {
    private static let floorDecibels: Float = -50

    private let converter: AVAudioConverter
    private let outputFormat: AVAudioFormat
    private let onLevel: @Sendable (Float) -> Void
    private let framesPerLevel: AVAudioFrameCount
    private let lock = NSLock()
    private var pcm = Data()
    private var isCapturing = false
    private var windowPeak: Float = 0
    private var windowFrames: AVAudioFrameCount = 0

    init?(inputFormat: AVAudioFormat, onLevel: @escaping @Sendable (Float) -> Void) {
        guard let outputFormat = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: true),
              let converter = AVAudioConverter(from: inputFormat, to: outputFormat) else { return nil }
        converter.downmix = true
        self.converter = converter
        self.outputFormat = outputFormat
        self.onLevel = onLevel
        framesPerLevel = AVAudioFrameCount(inputFormat.sampleRate * 0.05)
    }

    func install(on node: AVAudioInputNode, format: AVAudioFormat) {
        node.installTap(onBus: 0, bufferSize: 1024, format: format) { [self] buffer, _ in
            process(buffer)
        }
    }

    private func process(_ buffer: AVAudioPCMBuffer) {
        reportLevel(for: buffer)

        let ratio = outputFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 64
        guard let output = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: capacity) else { return }
        var delivered = false
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            if delivered {
                status.pointee = .noDataNow
                return nil
            }
            delivered = true
            status.pointee = .haveData
            return buffer
        }
        guard error == nil, output.frameLength > 0, let samples = output.int16ChannelData else { return }
        let bytes = Data(bytes: samples[0], count: Int(output.frameLength) * MemoryLayout<Int16>.size)
        lock.lock()
        if isCapturing { pcm.append(bytes) }
        lock.unlock()
    }

    private func reportLevel(for buffer: AVAudioPCMBuffer) {
        guard let channels = buffer.floatChannelData, buffer.frameLength > 0 else { return }
        let frames = Int(buffer.frameLength)
        var sum: Float = 0
        for index in 0..<frames {
            let sample = channels[0][index]
            sum += sample * sample
        }
        let rms = (sum / Float(frames)).squareRoot()
        let decibels = 20 * log10(max(rms, 0.000_001))
        let normalized = min(max((decibels - Self.floorDecibels) / -Self.floorDecibels, 0), 1)

        windowPeak = max(windowPeak, normalized)
        windowFrames += buffer.frameLength
        if windowFrames >= framesPerLevel {
            onLevel(windowPeak)
            windowPeak = 0
            windowFrames = 0
        }
    }

    func beginCapture() {
        lock.lock()
        pcm = Data()
        isCapturing = true
        lock.unlock()
    }

    /// The captured audio as a WAV file, or nil when shorter than `minimumDuration` seconds.
    func endCapture(minimumDuration: Double) -> Data? {
        lock.lock()
        let samples = pcm
        pcm = Data()
        isCapturing = false
        lock.unlock()
        let sampleRate = UInt32(outputFormat.sampleRate)
        guard Double(samples.count) / Double(sampleRate * 2) >= minimumDuration else { return nil }
        return Self.wav(samples: samples, sampleRate: sampleRate)
    }

    /// Wraps mono 16-bit PCM samples in a WAV header.
    static func wav(samples: Data, sampleRate: UInt32) -> Data {
        let byteRate = sampleRate * 2
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: Array("RIFF".utf8))
        append(UInt32(36 + samples.count))
        data.append(contentsOf: Array("WAVEfmt ".utf8))
        append(UInt32(16))        // fmt chunk size
        append(UInt16(1))         // PCM
        append(UInt16(1))         // mono
        append(sampleRate)
        append(byteRate)
        append(UInt16(2))         // block align
        append(UInt16(16))        // bits per sample
        data.append(contentsOf: Array("data".utf8))
        append(UInt32(samples.count))
        data.append(samples)
        return data
    }
}
