import Testing
@testable import SwiftChat

@MainActor
struct PDFBlockTests {
    @Test func pdfBlockIsSplitFromTheTextAndParsed() {
        let json = #"{"title":"Muestra","path":"/workspace/a.pdf"}"#
        let answer = "Listo.\n```pdf\n\(json)\n```\nFin."
        #expect(ChartMarkdown.parts(of: answer) == [.text("Listo."), .pdf(json: "\n\(json)\n", closed: true), .text("Fin.")])
        #expect(PDFEntry.parse(json) == PDFEntry(title: "Muestra", path: "/workspace/a.pdf"))
        #expect(PDFEntry.parse(#"{"title":"Clave","path":"/workspace/a.txt"}"#) == nil)
        #expect(ChartMarkdown.hidingCharts(in: "```pdf\n{") == "Preparando PDF…")
    }
}
