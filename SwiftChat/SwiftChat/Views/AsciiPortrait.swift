import SwiftUI

/// Makima drawn with characters. While she speaks, the ones around her mouth change.
struct AsciiPortrait: View {
    var isTalking: Bool

    @State private var clip: AsciiClip?
    @State private var start = Date.now

    var body: some View {
        Color.clear
            .aspectRatio(AsciiClip.aspectRatio, contentMode: .fit)
            .overlay {
                if let clip {
                    ZStack {
                        AsciiLayer(clip: clip, cells: clip.still)
                            // The soft light around the characters.
                            .overlay {
                                AsciiLayer(clip: clip, cells: clip.still)
                                    .blur(radius: 5)
                                    .brightness(0.2)
                                    .opacity(0.5)
                                    .blendMode(.screen)
                            }
                        TimelineView(.animation(minimumInterval: 1 / AsciiClip.rate, paused: !isTalking)) { timeline in
                            AsciiLayer(clip: clip, cells: clip.moving[isTalking ? index(at: timeline.date, in: clip) : 0])
                        }
                    }
                    .transition(.opacity)
                }
            }
            .compositingGroup()
            // The clip starts and ends with the mouth closed.
            .onChange(of: isTalking) { if isTalking { start = .now } }
            .task {
                let loaded = await AsciiClip.load()
                withAnimation(.easeOut(duration: 0.3)) { clip = loaded }
            }
    }

    private func index(at date: Date, in clip: AsciiClip) -> Int {
        Int(max(0, date.timeIntervalSince(start)) * AsciiClip.rate) % clip.moving.count
    }
}

private struct AsciiLayer: View {
    let clip: AsciiClip
    let cells: [AsciiClip.Cell]

    var body: some View {
        Canvas { context, size in
            let width = size.width / CGFloat(clip.columns), height = size.height / CGFloat(clip.rows)
            let glyphs = AsciiClip.glyphs.map {
                context.resolve(Text($0).font(.custom("Menlo", fixedSize: height / 1.2)).foregroundStyle(.white))
            }
            for cell in cells {
                context.draw(glyphs[cell.level - 1], at: CGPoint(x: (CGFloat(cell.column) + 0.5) * width,
                                                               y: (CGFloat(cell.row) + 0.5) * height))
            }
        }
    }
}

/// The frames of makima-portrait.txt. Its first line gives the columns and rows; then come the
/// frames, one text line per row, where a space is dark and 1 to 5 are ever larger dots.
nonisolated struct AsciiClip: Sendable {
    struct Cell: Sendable {
        let column, row, level: Int
    }

    static let glyphs = ["·", "∙", "•", "⦁", "●"]
    static let rate = 25.0
    static let aspectRatio = 786.0 / 800

    let columns, rows: Int
    /// Characters that never change, drawn once.
    let still: [Cell]
    /// The rest, for each frame.
    let moving: [[Cell]]

    @concurrent static func load() async -> AsciiClip? {
        guard let url = Bundle.main.url(forResource: "makima-portrait", withExtension: "txt"),
              let text = try? Data(contentsOf: url) else { return nil }
        return AsciiClip(text)
    }

    init?(_ text: Data) {
        let lines = text.split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false)
        let size = String(decoding: lines[0], as: UTF8.self).split(separator: " ").compactMap { Int($0) }
        guard size.count == 2, size[0] > 0, size[1] > 0, lines.count > size[1] else { return nil }
        let (columns, rows) = (size[0], size[1])
        let frames = (0..<(lines.count - 1) / rows).map { frame in
            var levels = [Int](repeating: 0, count: columns * rows)
            for row in 0..<rows {
                for (column, character) in lines[1 + frame * rows + row].prefix(columns).enumerated() {
                    levels[row * columns + column] = min(Self.glyphs.count, max(0, Int(character) - 48))
                }
            }
            return levels
        }
        let changes = (0..<columns * rows).map { index in frames.contains { $0[index] != frames[0][index] } }
        func cells(of frame: [Int], changing: Bool) -> [Cell] {
            frame.indices.compactMap { index in
                guard frame[index] > 0, changes[index] == changing else { return nil }
                return Cell(column: index % columns, row: index / columns, level: frame[index])
            }
        }
        self.columns = columns
        self.rows = rows
        still = cells(of: frames[0], changing: false)
        moving = frames.map { cells(of: $0, changing: true) }
    }
}
