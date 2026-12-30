import QuickLook
import SwiftUI

/// The JSON inside a ```pdf block, written by Makima.
struct PDFEntry: Decodable, Equatable {
    let title: String
    let path: String

    static func parse(_ json: String) -> PDFEntry? {
        guard let entry = try? JSONDecoder().decode(PDFEntry.self, from: Data(json.utf8)),
              !entry.title.isEmpty, entry.path.lowercased().hasSuffix(".pdf") else { return nil }
        return entry
    }

    /// Downloads the file from the private server. Quick Look needs it on disk.
    @MainActor func download() async throws -> URL {
        // Encodes "+" too, which the server would read as a space.
        let query = path.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        guard let url = URL(string: "https://\(AppConfig.shared.apiHost)/v1/files?path=\(query)") else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(AppConfig.shared.apiKey)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: (path as NSString).lastPathComponent)
        try data.write(to: file, options: .completeFileProtection)
        return file
    }
}

/// The card of a PDF. Quick Look shows it and brings sharing, saving and printing.
struct PDFBlockView: View {
    let json: String
    let closed: Bool
    @State private var file: URL?
    @State private var isLoading = false
    @State private var failed = false

    var body: some View {
        if closed, let entry = PDFEntry.parse(json) {
            Button { Task { await open(entry) } } label: {
                HStack(spacing: 14) {
                    Image(systemName: "doc.richtext").font(.title2).frame(width: 44)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(entry.title).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                        Text(failed ? "No se pudo abrir. Tocá para reintentar" : "PDF · Tocá para abrir")
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    Spacer(minLength: 0)
                    if isLoading { ProgressView().tint(.white) }
                }
                .foregroundStyle(.white)
                .padding(14)
                .background(.white.opacity(0.06), in: .rect(cornerRadius: 18))
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(isLoading)
            .quickLookPreview($file)
        } else {
            Label(closed ? "No se pudo leer el PDF" : "Preparando PDF…", systemImage: "doc.richtext")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.45))
        }
    }

    private func open(_ entry: PDFEntry) async {
        isLoading = true
        defer { isLoading = false }
        do {
            file = try await entry.download()
            failed = false
        } catch {
            failed = true
        }
    }
}
