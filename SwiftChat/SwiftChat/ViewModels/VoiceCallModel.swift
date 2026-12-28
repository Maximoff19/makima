import AVFoundation
import Combine
import SwiftUI

/// Runs a call with Makima: greet, then listen, think and speak until someone hangs up.
@MainActor
final class VoiceCallModel: ObservableObject {
    enum Phase: Equatable {
        case connecting, listening, thinking, speaking
        case failed(String)
    }

    static let greeting = "Hola, soy Makima. ¿En qué te ayudo?"
    private static let retry = "Tuve un problema para responderte. ¿Probamos de nuevo?"
    /// Without speech for this long the recording starts over, so it never grows without limit.
    private static let quietLimit: TimeInterval = 30

    @Published private(set) var phase = Phase.connecting
    /// What the user said last, shown while Makima thinks.
    @Published private(set) var heard = ""
    /// Microphone level (0...1) while listening.
    @Published private(set) var level = 0.0

    /// While muted the microphone is really off, not just ignored.
    @Published private(set) var isMuted = false
    /// True once hung up, from the screen or from the Live Activity.
    @Published private(set) var isOver = false

    let speaker = SpeechSpeaker()
    private let recorder = AudioRecorder(isInCall: true)
    private let silence = SilentPlayer()
    private weak var chat: ChatViewModel?
    private let activity = CallActivity()
    private var activityUpdates: AnyCancellable?
    private var loop: Task<Void, Never>?
    private var endTurnRequested = false
    private var fillers = CallFillers()
    /// Set when the user taps Makima while it fills the wait: it stays quiet until the answer.
    private var fillersSilenced = false
    private var answerArrived = false

    func start(chat: ChatViewModel) {
        guard loop == nil, !isOver else { return }
        UIApplication.shared.isIdleTimerDisabled = true
        self.chat = chat
        chat.callStarted()
        activity.start()
        CallControls.toggleMute = { [weak self] in self?.toggleMute() }
        CallControls.hangUp = { [weak self] in self?.hangUp() }
        activityUpdates = $phase.combineLatest($isMuted)
            .map { CallActivity.state(for: $0, isMuted: $1) }
            .removeDuplicates()
            .dropFirst()
            .sink { [activity] in activity.show($0) }
        loop = Task { [weak self] in await self?.run(chat: chat) }
    }

    /// Ends the call. An answer already on its way still arrives in the chat.
    func hangUp() {
        guard !isOver else { return }
        isOver = true
        loop?.cancel()
        loop = nil
        speaker.stop()
        silence.stop()
        recorder.endCall()
        activityUpdates = nil
        activity.end()
        CallControls.toggleMute = nil
        CallControls.hangUp = nil
        // Last: it gives the audio session back to the chat.
        chat?.callEnded()
        UIApplication.shared.isIdleTimerDisabled = false
    }

    /// Muting mid-sentence drops what was being recorded; Makima keeps talking if it was.
    func toggleMute() {
        isMuted.toggle()
        if isMuted {
            recorder.turnOffMicrophone()
        } else {
            // Right away, not on the next turn, when iOS may no longer allow it.
            do {
                try recorder.turnOnMicrophone()
            } catch {
                // On screen the next turn tries again. In the background it would fail and end
                // the call, so it stays muted until the user tries again.
                if UIApplication.shared.applicationState == .background { isMuted = true }
            }
        }
    }

    /// Tapping Makima takes the turn: it cuts the voice short, or sends what was said so far.
    func takeTurn() {
        switch phase {
        case .speaking:
            fillersSilenced = true
            speaker.stop()
        case .listening: endTurnRequested = true
        default: break
        }
    }

    private func run(chat: ChatViewModel) async {
        do {
            try await recorder.prepare()
            silence.start()
            if !isMuted { try recorder.turnOnMicrophone() }
            Task { await TranscriptionService.warmUp() }
            await say(Self.greeting)
            while !Task.isCancelled {
                guard let wav = try await listen() else { continue }
                phase = .thinking
                let text: String
                do {
                    text = try await TranscriptionService.transcribe(wav: wav, trustsSilence: true)
                } catch {
                    if !Task.isCancelled { await say(Self.retry) }
                    continue
                }
                guard !Task.isCancelled else { return }
                guard !text.isEmpty else { continue }
                heard = text
                let answer = await answer(to: text, chat: chat)
                guard !Task.isCancelled else { return }
                await say(answer.map(CallSpeech.speakable) ?? Self.retry)
            }
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            phase = .failed(error.localizedDescription)
        }
    }

    /// Asks and, until the answer arrives, breaks the silence with short phrases. The request
    /// runs on its own, so talking never holds it back; a phrase already started is let finish.
    private func answer(to text: String, chat: ChatViewModel) async -> String? {
        answerArrived = false
        fillersSilenced = false
        fillers.startTurn(for: text)
        let request = Task {
            defer { answerArrived = true }
            return await chat.ask(text)
        }
        var quietSince = ContinuousClock.now
        while !answerArrived, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(50))
            guard !answerArrived, !Task.isCancelled else { break }
            let quiet = (ContinuousClock.now - quietSince) / .seconds(1)
            let work = CallFillers.work(for: chat.currentChat?.messages.last?.agentActivity?.stage)
            guard !fillersSilenced, let phrase = fillers.next(quiet: quiet, work: work) else { continue }
            phase = .speaking
            await speaker.speak(phrase)
            quietSince = .now
            // With the answer here Makima goes straight on, without a flash of "thinking".
            if !answerArrived, !Task.isCancelled { phase = .thinking }
        }
        // After hanging up nobody waits: the answer still reaches the chat.
        guard !Task.isCancelled else { return nil }
        return await request.value
    }

    private func say(_ text: String) async {
        phase = .speaking
        silence.keepAlive()
        // An answer that is only a chart or a table has nothing to read aloud.
        await speaker.speak(text.isEmpty ? "Te dejé la respuesta en el chat." : text)
        // Let the speaker fall silent so the microphone does not catch its tail.
        try? await Task.sleep(for: .milliseconds(200))
    }

    /// Records one turn; nil when nothing was said.
    private func listen() async throws -> Data? {
        heard = ""
        phase = .listening
        silence.keepAlive()
        while isMuted { try await Task.sleep(for: .milliseconds(100)) }
        endTurnRequested = false
        try await recorder.start()
        defer {
            recorder.cancel()
            level = 0
        }
        try Task.checkCancellation()

        var detector = EndOfSpeechDetector()
        var last = ContinuousClock.now
        let started = last
        while detector.state != .finished, !endTurnRequested {
            try await Task.sleep(for: .milliseconds(50))
            if isMuted || !recorder.isMicrophoneOn { return nil }
            let now = ContinuousClock.now
            level = Double(recorder.levels.last ?? 0)
            detector.feed(level: level, duration: (now - last) / .seconds(1))
            last = now
            if detector.state == .waiting, (now - started) / .seconds(1) > Self.quietLimit { return nil }
        }
        return detector.state == .waiting ? nil : recorder.stop()
    }
}
