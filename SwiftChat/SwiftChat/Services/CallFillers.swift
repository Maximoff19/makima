import Foundation

/// What Makima says in a call while the answer is on its way, and when. The phrases only claim
/// what is really happening: a task is mentioned once its tool has started.
struct CallFillers {
    enum Work: CaseIterable {
        /// No tool yet: just thinking.
        case thinking
        case searching, remembering, reading
        /// Running commands, editing files and any other task.
        case working
    }

    /// Leaves room for an answer that is almost there, and for a natural beat after the user.
    static let firstPause: TimeInterval = 0.35
    /// A step that has just started is worth telling soon, but not glued to the last phrase.
    static let newStepPause: TimeInterval = 1.5

    private var count = 0
    private var toldWork = Work.thinking
    /// Kept between turns, so two questions in a row do not start alike.
    private var recent: [String] = []

    mutating func startTurn() {
        count = 0
        toldWork = .thinking
    }

    /// The phrase to say now, if any. `quiet` is the silence since the user or Makima last spoke.
    mutating func next(quiet: TimeInterval, work: Work) -> String? {
        let isNewStep = work != .thinking && work != toldWork
        let pause: TimeInterval = if count == 0 {
            Self.firstPause
        } else if isNewStep {
            Self.newStepPause
        } else {
            Self.longPause(after: count)
        }
        guard quiet >= pause else { return nil }

        let options = count == 0 && work == .thinking ? Self.openings : Self.phrases(for: work)
        let fresh = options.filter { !recent.contains($0) }
        guard let phrase = fresh.randomElement() ?? options.first(where: { $0 != recent.last }) else { return nil }
        count += 1
        toldWork = work
        recent = (recent + [phrase]).suffix(3)
        return phrase
    }

    /// The longer the wait, the more spaced the phrases: 5, 8 and then every 11 seconds.
    static func longPause(after count: Int) -> TimeInterval {
        min(5 + 3 * Double(count - 1), 11)
    }

    static func work(for stage: AgentActivity.Stage?) -> Work {
        switch stage {
        case .searching: .searching
        case .memory: .remembering
        case .reading: .reading
        case .editing, .runningCommand, .deploying, .testing, .planning, .loadingSkill, .working: .working
        case .waiting, .thinking, .composing, nil: .thinking
        }
    }

    static let openings = [
        "A ver…", "Dame un momento.", "Okay, dame un segundo.", "Mmm, a ver…", "Dejame pensar un segundo.",
    ]

    static func phrases(for work: Work) -> [String] {
        switch work {
        case .thinking:
            ["Sigo con esto, dame un momento.", "Un momentito más.", "Todavía lo estoy pensando.", "Aguantame un segundo más."]
        case .searching:
            ["Lo estoy buscando.", "Estoy investigando eso.", "Sigo buscando, dame un momento."]
        case .remembering:
            ["Estoy revisando mi memoria.", "Dejame hacer memoria.", "Estoy buscando en lo que ya hablamos."]
        case .reading:
            ["Lo estoy leyendo.", "Estoy mirando lo que encontré.", "Dame un segundo que lo leo."]
        case .working:
            ["Estoy trabajando en eso.", "Dame un momento, lo estoy haciendo.", "Sigo con eso."]
        }
    }
}
