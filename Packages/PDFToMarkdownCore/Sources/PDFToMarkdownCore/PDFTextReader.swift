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
        return all.selectionsByLine().flatMap { selection -> [TextLine] in
            let ranges = (0..<selection.numberOfTextRanges(on: page)).map { selection.range(at: $0, on: page) }
            guard ranges.count == 1, let line = line(from: selection, range: ranges[0], on: page) else {
                return line(from: selection, range: nil, on: page).map { [$0] } ?? []
            }
            // Szeroki odstęp oddziela kolumny tabeli albo szpalty, a nie słowa.
            return cut(line, on: page) { $1.minX - $0.maxX > line.fontSize * 1.5 }
        }
    }

    /// Dzieli linię, która przechodzi przez kilka fragmentów układu, np. sąsiednie kolumny.
    static func split(_ line: TextLine, at regions: [CGRect], on page: PDFPage) -> [TextLine] {
        let crossed = regions
            .filter { $0.minY < line.box.midY && $0.maxY > line.box.midY }
            .filter { min($0.maxX, line.box.maxX) - max($0.minX, line.box.minX) > line.box.height * 0.5 }
            .sorted { $0.minX < $1.minX }
        guard crossed.count > 1 else { return [line] }
        let borders = zip(crossed, crossed.dropFirst()).map { ($0.maxX + $1.minX) / 2 }
        return cut(line, on: page) { previous, next in borders.contains { previous.midX < $0 && next.midX > $0 } }
    }

    /// Tnie linię między słowami, dla których `isBorder` zwraca prawdę. Żaden znak nie ginie.
    private static func cut(_ line: TextLine, on page: PDFPage, where isBorder: (CGRect, CGRect) -> Bool) -> [TextLine] {
        guard let range = line.range, page.rotation == 0, let string = page.string as NSString?,
              NSMaxRange(range) <= string.length else { return [line] }
        let toView = page.transform(for: box)
        // PDFKit dolicza do ramki linii odstęp aż do następnej kolumny, więc szerokość bierzemy ze słów.
        // `characterBounds(at:)` się nie nadaje, bo numeruje znaki inaczej niż `string`.
        var parts: [(range: NSRange, box: CGRect)] = []
        var previous: CGRect?
        for word in words(of: string, in: range) {
            guard let bounds = page.selection(for: word)?.bounds(for: page).applying(toView), !bounds.isEmpty else { return [line] }
            if let previous, !isBorder(previous, bounds) {
                parts[parts.count - 1].range = NSUnionRange(parts[parts.count - 1].range, word)
                parts[parts.count - 1].box = parts[parts.count - 1].box.union(bounds)
            } else {
                parts.append((word, bounds))
            }
            previous = bounds
        }
        let lines = parts.compactMap { part -> TextLine? in
            var line = page.selection(for: part.range).flatMap { self.line(from: $0, range: part.range, on: page) }
            line?.box = part.box
            return line
        }
        let letters = { (text: String) in text.filter { !$0.isWhitespace } }
        return letters(lines.map(\.text).joined()) == letters(line.text) ? lines : [line]
    }

    private static func words(of string: NSString, in range: NSRange) -> [NSRange] {
        var words: [NSRange] = []
        var position = range.location
        while position < NSMaxRange(range) {
            let rest = NSRange(location: position, length: NSMaxRange(range) - position)
            let space = string.rangeOfCharacter(from: .whitespacesAndNewlines, range: rest)
            let end = space.location == NSNotFound ? NSMaxRange(range) : space.location
            if end > position { words.append(NSRange(location: position, length: end - position)) }
            position = space.location == NSNotFound ? end : NSMaxRange(space)
        }
        return words
    }

    private static func line(from selection: PDFSelection, range: NSRange?, on page: PDFPage) -> TextLine? {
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
            isBold: boldCount * 10 >= text.count * 8,
            range: range
        )
    }
}
