import AppKit
import PDFKit

/// Czyta warstwę tekstową strony razem z położeniem i fontem.
enum PDFTextReader {
    static let box = PDFDisplayBox.cropBox

    /// Rozmiar strony po uwzględnieniu jej obrotu.
    static func size(of page: PDFPage) -> CGSize {
        let size = page.bounds(for: box).size
        return page.rotation % 180 == 0 ? size : CGSize(width: size.height, height: size.width)
    }

    static func lines(of page: PDFPage) -> [TextLine] {
        guard let all = page.selection(for: page.bounds(for: box)) else { return [] }
        return all.selectionsByLine().compactMap { line(from: $0, on: page) }
    }

    /// Dzieli linię, która przechodzi przez kilka fragmentów układu, np. sąsiednie kolumny.
    /// Gdy po podziale nie zgadza się tekst, zostawia linię w całości.
    static func split(_ line: TextLine, at regions: [CGRect], on page: PDFPage) -> [TextLine] {
        let crossed = regions
            .filter { $0.minY < line.box.midY && $0.maxY > line.box.midY }
            .filter { min($0.maxX, line.box.maxX) - max($0.minX, line.box.minX) > line.box.height * 0.5 }
            .sorted { $0.minX < $1.minX }
        guard crossed.count > 1 else { return [line] }
        let borders = zip(crossed, crossed.dropFirst()).map { ($0.maxX + $1.minX) / 2 }
        let edges = [line.box.minX - 1] + borders + [line.box.maxX + 1]
        let toPage = page.transform(for: box).inverted()
        let parts = zip(edges, edges.dropFirst()).compactMap { left, right -> TextLine? in
            guard right > left else { return nil }
            let part = CGRect(x: left, y: line.box.minY, width: right - left, height: line.box.height)
            return page.selection(for: part.applying(toPage)).flatMap { self.line(from: $0, on: page) }
        }
        let letters = { (text: String) in text.filter { !$0.isWhitespace } }
        return letters(parts.map(\.text).joined()) == letters(line.text) ? parts : [line]
    }

    private static func line(from selection: PDFSelection, on page: PDFPage) -> TextLine? {
        let text = (selection.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let box = selection.bounds(for: page).applying(page.transform(for: box))
        var sizes: [CGFloat: Int] = [:]
        var boldCount = 0
        if let attributed = selection.attributedString {
            attributed.enumerateAttribute(.font, in: NSRange(location: 0, length: attributed.length)) { value, range, _ in
                guard let font = value as? NSFont else { return }
                sizes[font.pointSize, default: 0] += range.length
                if font.fontDescriptor.symbolicTraits.contains(.bold) || font.fontName.localizedCaseInsensitiveContains("bold") {
                    boldCount += range.length
                }
            }
        }
        let height = page.rotation % 180 == 0 ? box.height : min(box.width, box.height)
        let size = sizes.max { ($0.value, $0.key) < ($1.value, $1.key) }?.key ?? height
        return TextLine(
            text: text,
            box: box,
            // Niektóre pliki podają font 1 pt powiększony macierzą. Wtedy mówi o nim wysokość linii.
            fontSize: (height * 0.5...height * 2).contains(size) ? size : height,
            isBold: boldCount * 10 >= text.count * 8
        )
    }
}
