//
//  ChartBlockView.swift
//  SwiftChat
//
//  Native charts for the ```chart blocks in Makima's answers.
//

import Charts
import SwiftUI

/// Splits an answer into its text and the blocks the app draws: ```chart, ```calendar and ```pdf.
enum ChartMarkdown {
    enum Part: Equatable {
        case text(String)
        case chart(json: String, closed: Bool)
        case calendar(json: String, closed: Bool)
        case pdf(json: String, closed: Bool)
    }

    static func parts(of markdown: String) -> [Part] {
        var parts: [Part] = []
        var rest = Substring(markdown)
        while let open = rest.range(of: "```(chart|calendar|pdf)", options: .regularExpression) {
            let kind = rest[open].dropFirst(3)
            func block(_ json: Substring, closed: Bool) -> Part {
                switch kind {
                case "chart": .chart(json: String(json), closed: closed)
                case "pdf": .pdf(json: String(json), closed: closed)
                default: .calendar(json: String(json), closed: closed)
                }
            }
            append(rest[..<open.lowerBound], to: &parts)
            let body = rest[open.upperBound...]
            guard let close = body.range(of: "```") else {
                parts.append(block(body, closed: false))
                return parts
            }
            parts.append(block(body[..<close.lowerBound], closed: true))
            rest = body[close.upperBound...]
        }
        append(rest, to: &parts)
        return parts
    }

    static func hasBlocks(_ markdown: String) -> Bool {
        markdown.contains("```chart") || markdown.contains("```calendar") || markdown.contains("```pdf")
    }

    /// While the answer streams as plain text, the JSON of a block must not show.
    static func hidingCharts(in markdown: String) -> String {
        guard hasBlocks(markdown) else { return markdown }
        return parts(of: markdown).map { part in
            switch part {
            case .text(let text): text
            case .chart: "Preparando gráfico…"
            case .calendar: "Preparando evento…"
            case .pdf: "Preparando PDF…"
            }
        }.joined(separator: "\n\n")
    }

    private static func append(_ text: Substring, to parts: inout [Part]) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { parts.append(.text(trimmed)) }
    }
}

/// A finished answer: Markdown with its charts drawn in place.
struct AnswerView: View {
    let content: String
    let isDarkMode: Bool

    var body: some View {
        if ChartMarkdown.hasBlocks(content) {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(ChartMarkdown.parts(of: content).enumerated()), id: \.offset) { _, part in
                    switch part {
                    case .text(let text):
                        LaTeXMarkdownView(content: text, isDarkMode: isDarkMode, isStreaming: false).equatable()
                    case .chart(let json, let closed):
                        ChartBlockView(json: json, closed: closed)
                    case .calendar(let json, let closed):
                        CalendarBlockView(json: json, closed: closed)
                    case .pdf(let json, let closed):
                        PDFBlockView(json: json, closed: closed)
                    }
                }
            }
        } else {
            LaTeXMarkdownView(content: content, isDarkMode: isDarkMode, isStreaming: false).equatable()
        }
    }
}

/// The JSON inside a ```chart block, written by Makima.
struct ChartSpec: Decodable, Equatable {
    struct Series: Decodable, Equatable {
        let name: String?
        let values: [Double]
    }

    let type: String
    let title: String?
    let unit: String?
    let labels: [String]
    let series: [Series]

    static func parse(_ json: String) -> ChartSpec? {
        guard let spec = try? JSONDecoder().decode(ChartSpec.self, from: Data(json.utf8)),
              !spec.labels.isEmpty, !spec.series.isEmpty,
              ["bar", "line", "area", "pie", "donut"].contains(spec.type) else { return nil }
        return spec
    }
}

private struct ChartPoint: Identifiable {
    let id: Int
    let series: String
    let label: String
    let value: Double
}

struct ChartBlockView: View {
    let json: String
    let closed: Bool

    var body: some View {
        if closed, let spec = ChartSpec.parse(json) {
            ChartCard(spec: spec)
        } else {
            HStack(spacing: 8) {
                Image(systemName: "chart.bar.xaxis")
                Text(closed ? "No se pudo mostrar el gráfico" : "Preparando gráfico…")
            }
            .font(.footnote)
            .foregroundStyle(.white.opacity(0.45))
            .padding(.vertical, 4)
        }
    }
}

private struct ChartCard: View {
    let spec: ChartSpec
    @State private var progress: Double = 0

    private static let palette: [Color] = [
        Color(hex: "FF3B30"), Color(hex: "FFB020"), .white, .white.opacity(0.5), .white.opacity(0.25),
    ]

    private var isRadial: Bool { spec.type == "pie" || spec.type == "donut" }

    private var points: [ChartPoint] {
        var result: [ChartPoint] = []
        let seriesList = isRadial ? Array(spec.series.prefix(1)) : spec.series
        for (seriesIndex, series) in seriesList.enumerated() {
            let name = series.name ?? "Serie \(seriesIndex + 1)"
            for (index, label) in spec.labels.enumerated() where index < series.values.count {
                result.append(ChartPoint(id: result.count, series: name, label: label, value: series.values[index]))
            }
        }
        return result
    }

    /// How many horizontal labels fit side by side on an iPhone-wide chart.
    private var labelCapacity: Int {
        let longest = spec.labels.map(\.count).max() ?? 0
        return max(2, 300 / (longest * 6 + 10))
    }

    private var labelsOverflow: Bool { spec.labels.count > labelCapacity }

    /// Bars name categories, so they keep every label; lines and areas show evenly spaced ones.
    private var axisLabels: [String] {
        guard spec.type != "bar", labelsOverflow else { return spec.labels }
        let step = (spec.labels.count + labelCapacity - 1) / labelCapacity
        return stride(from: 0, to: spec.labels.count, by: step).map { spec.labels[$0] }
    }

    private var seriesNames: [String] {
        spec.series.enumerated().map { $1.name ?? "Serie \($0 + 1)" }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title = spec.title, !title.isEmpty {
                Text(title)
                    .font(.subheadline.weight(.semibold))
            }
            chart
                .frame(height: isRadial ? 220 : 200)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear {
            withAnimation(.easeOut(duration: 0.8)) { progress = 1 }
        }
    }

    @ViewBuilder private var chart: some View {
        if isRadial {
            Chart(points) { point in
                SectorMark(
                    angle: .value("Valor", point.value * progress),
                    innerRadius: .ratio(spec.type == "donut" ? 0.6 : 0),
                    angularInset: 1.5
                )
                .cornerRadius(3)
                .foregroundStyle(by: .value("Etiqueta", point.label))
            }
            .chartForegroundStyleScale(range: Self.palette)
            .chartLegend(position: .trailing, alignment: .center)
        } else {
            let shown = Set(axisLabels)
            Chart(points) { point in
                switch spec.type {
                case "line":
                    LineMark(x: .value("Etiqueta", point.label), y: .value("Valor", point.value * progress))
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(by: .value("Serie", point.series))
                        .symbol(by: .value("Serie", point.series))
                        .symbolSize(spec.labels.count > 12 ? 0 : 36)
                case "area":
                    AreaMark(x: .value("Etiqueta", point.label), y: .value("Valor", point.value * progress))
                        .interpolationMethod(.catmullRom)
                        .foregroundStyle(by: .value("Serie", point.series))
                        .opacity(0.7)
                default:
                    BarMark(x: .value("Etiqueta", point.label), y: .value("Valor", point.value * progress))
                        .foregroundStyle(by: .value("Serie", point.series))
                        .position(by: .value("Serie", point.series))
                        .cornerRadius(4)
                }
            }
            .chartForegroundStyleScale(domain: seriesNames, range: Array(Self.palette.prefix(max(1, seriesNames.count))))
            .chartLegend(seriesNames.count > 1 ? .visible : .hidden)
            .chartYAxis {
                AxisMarks { value in
                    AxisGridLine().foregroundStyle(.white.opacity(0.1))
                    AxisValueLabel {
                        if let number = value.as(Double.self) {
                            Text(format(number)).foregroundStyle(.white.opacity(0.5))
                        }
                    }
                }
            }
            .chartXAxis {
                // A text axis draws every category even when given fewer values, so skip them here.
                AxisMarks(values: spec.labels) { value in
                    if let label = value.as(String.self), shown.contains(label) {
                        AxisValueLabel(orientation: spec.type == "bar" && labelsOverflow ? .vertical : .horizontal)
                            .foregroundStyle(.white.opacity(0.5))
                    }
                }
            }
        }
    }

    private func format(_ number: Double) -> String {
        let text = number.formatted(.number.notation(.compactName).precision(.fractionLength(0...1)))
        guard let unit = spec.unit, !unit.isEmpty else { return text }
        // Currency goes before the number ("$5", "S/5"); every other unit goes after it.
        let isCurrency = unit.unicodeScalars.contains { $0.properties.generalCategory == .currencySymbol } || unit.hasPrefix("S/")
        return isCurrency ? unit + text : text + unit
    }
}
