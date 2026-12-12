import CoreGraphics
import Foundation

/// Zapisuje treść stron jako Markdown. Poziomy nagłówków wynikają z rozmiarów pisma w całym dokumencie.
struct MarkdownWriter {
    private let options: ConversionOptions
    private let bodySize: CGFloat
    /// Rozmiary nagłówków od największego. Pozycja to poziom.
    private var headingSizes: [CGFloat] = []

    init(pages: [[PageBlock]], options: ConversionOptions) {
        self.options = options
        bodySize = Self.bodySize(of: pages)
        let sizes = pages.joined().compactMap { block -> CGFloat? in
            guard case .paragraph(let lines) = block, isLargeHeading(lines) else { return nil }
            return lines[0].fontSize
        }
        for size in sizes.sorted(by: >) where size < (headingSizes.last ?? .infinity) * 0.9 {
            headingSizes.append(size)
        }
    }

    func markdown(for blocks: [PageBlock]) -> String {
        var output: [String] = []
        var paragraph: (text: String, size: CGFloat)?
        func endParagraph() {
            if let text = paragraph?.text { output.append(TextCleanup.apply(to: text, options: options)) }
            paragraph = nil
        }
        for block in blocks {
            if case .paragraph(let lines) = block, headingLevel(of: lines) == nil {
                let text = PageLayout.text(of: lines)
                if let previous = paragraph, abs(previous.size - lines[0].fontSize) < previous.size * 0.15,
                   Self.continues(previous.text, with: text) {
                    paragraph?.text += "\n" + text
                } else {
                    endParagraph()
                    paragraph = (text, lines[0].fontSize)
                }
                continue
            }
            endParagraph()
            switch block {
            case .paragraph(let lines):
                output.append(String(repeating: "#", count: headingLevel(of: lines) ?? 1) + " " + singleLine(PageLayout.text(of: lines)))
            case .list(let items): output.append(list(items))
            case .table(let rows): output.append(options.tables == .html ? htmlTable(rows) : table(rows))
            case .image(let link): output.append(link)
            }
        }
        endParagraph()
        return output.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    /// Czy akapit jest dalszym ciągiem poprzedniego, np. po przejściu do następnej kolumny.
    private static func continues(_ previous: String, with next: String) -> Bool {
        guard let last = previous.last, next.first?.isLowercase == true else { return false }
        if "-,\u{AD}".contains(last) { return true }
        // Krótkie teksty bez kropki to zwykle osobne etykiety, np. pola formularza.
        return (last.isLetter || last.isNumber) && previous.count >= 40
    }

    // MARK: Nagłówki

    private func headingLevel(of lines: [TextLine]) -> Int? {
        if isLargeHeading(lines) {
            let index = headingSizes.lastIndex { lines[0].fontSize <= $0 } ?? 0
            return min(index + 1, 6)
        }
        if isBoldHeading(lines) {
            return min(max(headingSizes.count + 1, 2), 6)
        }
        return nil
    }

    private func isLargeHeading(_ lines: [TextLine]) -> Bool {
        let text = PageLayout.text(of: lines)
        let threshold = lines[0].isEstimated ? 1.25 : 1.15
        return lines[0].fontSize >= bodySize * threshold && PageLayout.rows(of: lines).count <= 3
            && text.count <= 200 && text.count(where: \.isLetter) >= 2
    }

    /// Śródtytuł wielkości zwykłego tekstu, wyróżniony samym pogrubieniem.
    private func isBoldHeading(_ lines: [TextLine]) -> Bool {
        let text = PageLayout.text(of: lines)
        return lines.allSatisfy(\.isBold) && lines[0].fontSize >= bodySize * 0.95
            && PageLayout.rows(of: lines).count == 1 && text.count <= 100
            && text.count(where: \.isLetter) >= 2 && !text.hasSuffix(".") && !text.hasSuffix(",") && !text.hasSuffix(":")
    }

    /// Mediana rozmiaru pisma ważona liczbą znaków.
    private static func bodySize(of pages: [[PageBlock]]) -> CGFloat {
        let lines = pages.joined().flatMap { block -> [TextLine] in
            switch block {
            case .paragraph(let lines): lines
            case .list(let items): items.flatMap(\.lines)
            case .table, .image: []
            }
        }.sorted { $0.fontSize < $1.fontSize }
        var remaining = lines.map(\.text.count).reduce(0, +) / 2
        for line in lines {
            remaining -= line.text.count
            if remaining <= 0 { return line.fontSize }
        }
        return 12
    }

    // MARK: Listy i tabele

    private func list(_ items: [PageBlock.ListItem]) -> String {
        items.map { item in
            // Markdown zna tylko liczby z kropką, więc inne oznaczenia ("a)", "1.2.") zostają w tekście.
            let isNumbered = item.number?.wholeMatch(of: /\d+\./) != nil
            let marker = isNumbered ? item.number! : "-"
            let label = isNumbered ? "" : item.number.map { $0 + " " } ?? ""
            return String(repeating: "    ", count: item.level) + marker + " " + label + singleLine(PageLayout.text(of: item.lines))
        }
        .joined(separator: "\n")
    }

    private func table(_ rows: [[String]]) -> String {
        let width = rows.map(\.count).max() ?? 0
        guard width > 0 else { return "" }
        var output = rows.map { row in
            let cells = row.map { singleLine($0).replacingOccurrences(of: "|", with: "\\|") }
            return "| " + (cells + Array(repeating: "", count: width - row.count)).joined(separator: " | ") + " |"
        }
        output.insert("|" + String(repeating: " --- |", count: width), at: 1)
        return output.joined(separator: "\n")
    }

    /// Bez pustych linii w środku, bo kończyłyby blok HTML w Markdownie.
    private func htmlTable(_ rows: [[String]]) -> String {
        let width = rows.map(\.count).max() ?? 0
        guard width > 0 else { return "" }
        let lines = rows.enumerated().map { index, row in
            let tag = index == 0 ? "th" : "td"
            let cells = (row + Array(repeating: "", count: width - row.count)).map { "<\(tag)>\(htmlCell($0))</\(tag)>" }
            return "  <tr>\(cells.joined())</tr>"
        }
        return (["<table>"] + lines + ["</table>"]).joined(separator: "\n")
    }

    private func htmlCell(_ text: String) -> String {
        singleLine(text)
            .replacing("&", with: "&amp;").replacing("<", with: "&lt;").replacing(">", with: "&gt;")
            // W bloku HTML odnośnik Markdown nie zadziała.
            .replacing(/!\[([^\]]*)\]\((_assets\/[^)]+)\)/) { "<img src=\"\($0.2)\" alt=\"\($0.1)\">" }
    }

    /// Nagłówek, punkt listy i komórka muszą być w jednym wierszu niezależnie od opcji.
    private func singleLine(_ text: String) -> String {
        TextCleanup.unwrapHardLineBreaks(options.joinHyphenatedWords ? TextCleanup.joinHyphenatedWords(text) : text)
    }
}
