import AVFoundation
import SwiftUI

/// The call portrait. While Makima speaks it plays a silent loop of her talking.
struct TalkingPortrait: View {
    var isTalking: Bool

    @State private var frames: [CGImage] = []
    @State private var start = Date.now

    var body: some View {
        Image("makima-call")
            .resizable()
            .scaledToFit()
            .overlay {
                if !frames.isEmpty {
                    TimelineView(.animation(minimumInterval: 1 / PortraitClip.rate, paused: !isTalking)) { timeline in
                        Image(decorative: frames[index(at: timeline.date)], scale: 1).resizable()
                    }
                    .opacity(isTalking ? 1 : 0)
                    .animation(.easeInOut(duration: 0.2), value: isTalking)
                }
            }
            .compositingGroup()
            // The clip starts and ends with the mouth closed.
            .onChange(of: isTalking) { if isTalking { start = .now } }
            .task { frames = await PortraitClip.load() }
    }

    private func index(at date: Date) -> Int {
        Int(max(0, date.timeIntervalSince(start)) * PortraitClip.rate) % frames.count
    }
}

/// Decoded up front instead of using a player: it never touches the call's audio session, loops
/// without a gap, and can be blended with the glow. 80 gray frames, about 50 MB during the call.
private nonisolated enum PortraitClip {
    static let rate = 25.0

    @concurrent static func load() async -> [CGImage] {
        guard let url = Bundle.main.url(forResource: "makima-talking", withExtension: "mp4") else { return [] }
        let asset = AVURLAsset(url: url)
        guard let track = try? await asset.loadTracks(withMediaType: .video).first,
              let reader = try? AVAssetReader(asset: asset) else { return [] }
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        ])
        reader.add(output)
        guard reader.startReading() else { return [] }
        var frames: [CGImage] = []
        while !Task.isCancelled, let sample = output.copyNextSampleBuffer() {
            if let buffer = CMSampleBufferGetImageBuffer(sample), let frame = gray(buffer) { frames.append(frame) }
        }
        return frames
    }

    private static func gray(_ buffer: CVPixelBuffer) -> CGImage? {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer)
        guard let color = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: width, height: height,
                                    bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                                    space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)?.makeImage(),
              let gray = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                   space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
        else { return nil }
        gray.draw(color, in: CGRect(x: 0, y: 0, width: width, height: height))
        return gray.makeImage()
    }
}
