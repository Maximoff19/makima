import Combine
import Foundation

/// One model the gateway can answer with. `id` is what a request sends.
struct AIModel: Codable, Hashable, Identifiable {
    /// Claude's fast model. Must match `FAST_MODEL_ID` in gateway/app.py.
    static let fastID = "makima-fast"
    static let standardID = "makima"

    let id: String
    let name: String
    let detail: String
}

/// A program on the server that runs models: Claude Code, Codex or OpenCode.
struct AIEngine: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    let models: [AIModel]
    /// False until the engine is connected on the server.
    let ready: Bool
    /// The model that answers calls.
    var fast: String?
}

/// The engines the gateway offers. The last answer is kept, so the picker works offline.
@MainActor
final class ModelCatalog: ObservableObject {
    static let shared = ModelCatalog()
    private static let cacheKey = "makima.modelCatalog"

    @Published private(set) var engines: [AIEngine]

    private init() {
        let cached = UserDefaults.standard.data(forKey: Self.cacheKey)
            .flatMap { try? JSONDecoder().decode([AIEngine].self, from: $0) }
        engines = cached ?? [AIEngine(id: "claude", name: "Claude", models: [
            AIModel(id: AIModel.fastID, name: "Makima Fast", detail: "Haiku · la más rápida"),
            AIModel(id: AIModel.standardID, name: "Makima", detail: "Sonnet · equilibrada"),
            AIModel(id: "makima-super", name: "Makima Super", detail: "Opus · para lo más difícil"),
        ], ready: true)]
    }

    func model(_ id: String) -> AIModel {
        engines.lazy.flatMap(\.models).first { $0.id == id }
            ?? AIModel(id: id, name: id.split(separator: "/").last.map(String.init) ?? id, detail: "")
    }

    func engine(of modelID: String) -> String? {
        engines.first { $0.models.contains { $0.id == modelID } }?.id
    }

    /// The quickest model of the same AI, for calls.
    func fastModel(for modelID: String) -> String {
        let engine = engines.first { $0.models.contains { $0.id == modelID } }
        return engine?.fast ?? engine?.models.first?.id ?? AIModel.fastID
    }

    func refresh() async {
        guard let url = URL(string: "https://\(AppConfig.shared.apiHost)/v1/models") else { return }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("Bearer \(AppConfig.shared.apiKey)", forHTTPHeaderField: "Authorization")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let fresh = try? JSONDecoder().decode([AIEngine].self, from: data), !fresh.isEmpty else { return }
        engines = fresh
        UserDefaults.standard.set(data, forKey: Self.cacheKey)
    }
}
