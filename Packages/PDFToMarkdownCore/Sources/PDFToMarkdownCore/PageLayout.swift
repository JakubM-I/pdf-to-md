import CoreGraphics
import Foundation

/// Linia tekstu z położeniem na wyświetlanej stronie (punkty, początek w lewym dolnym rogu).
struct TextLine: Equatable {
    var text: String
    var box: CGRect
    var fontSize: CGFloat
    var isBold = false
    /// Rozmiar oszacowany z obrazu (OCR), więc mniej dokładny niż odczytany z fontu.
    var isEstimated = false
}

/// Fragment strony wskazany przez analizę układu, w kolejności czytania.
enum LayoutRegion: Equatable {
    case paragraph(CGRect)
    case list(CGRect, items: [CGRect])
    case table(CGRect, rows: [[CGRect]])

    var box: CGRect {
        switch self {
        case .paragraph(let box), .list(let box, _), .table(let box, _): box
        }
    }
}

/// Treść strony po przypisaniu linii do fragmentów układu.
enum PageBlock: Equatable {
    case paragraph([TextLine])
    case list([ListItem])
    case table([[String]])

    struct ListItem: Equatable {
        var level: Int
        /// Numer albo litera ("2.", "a)"). Dla punktorów `nil`.
        var number: String?
        var lines: [TextLine]
    }
}

enum PageLayout {
    /// Układa linie według fragmentów. Żadna linia nie ginie: to, czego analiza układu
    /// nie objęła, trafia do osobnych akapitów we właściwym miejscu strony.
    static func blocks(lines: [TextLine], regions: [LayoutRegion]) -> [PageBlock] {
        var regions = regions
        var assigned: [[TextLine]] = Array(repeating: [], count: regions.count)
        var missed: [TextLine] = []
        for line in lines {
            let overlaps = regions.map { overlap(of: line.box, with: $0.box) }
            if let best = overlaps.indices.max(by: { overlaps[$0] < overlaps[$1] }), overlaps[best] > 0.3 {
                assigned[best].append(line)
            } else {
                missed.append(line)
            }
        }
        // Od góry, żeby kolejne linie mogły dołączać do poprzednich.
        for line in rows(of: missed).flatMap(\.self) {
            if let index = regions.indices.first(where: { continues(regions[$0], assigned[$0], with: line) }) {
                assigned[index].append(line)
                regions[index] = .paragraph(regions[index].box.union(line.box))
            } else {
                let position = position(of: line, in: regions)
                regions.insert(.paragraph(line.box), at: position)
                assigned.insert([line], at: position)
            }
        }
        return zip(regions, assigned).flatMap { region, lines -> [PageBlock] in
            guard !lines.isEmpty else { return [] }
            return switch region {
            case .paragraph: paragraphs(from: lines)
            case .list(_, let items): [list(from: lines, items: items)]
            case .table(_, let rows): [table(from: lines, rows: rows)]
            }
        }
    }

    /// Czy linia leży tuż pod ostatnią linią akapitu, w tej samej kolumnie.
    private static func continues(_ region: LayoutRegion, _ lines: [TextLine], with line: TextLine) -> Bool {
        guard case .paragraph = region, let last = lines.min(by: { $0.box.minY < $1.box.minY }) else { return false }
        return sharesColumn(last.box, line.box) && isSameFont(last, line)
            && last.box.minY > line.box.minY && last.box.minY - line.box.maxY < line.box.height * 0.8
    }

    /// Miejsce za wszystkimi fragmentami powyżej w tej samej kolumnie, ale po kolumnach z lewej strony.
    private static func position(of line: TextLine, in regions: [LayoutRegion]) -> Int {
        let above = regions.lastIndex { $0.box.minY >= line.box.midY && sharesColumn($0.box, line.box) }
        var position = above.map { $0 + 1 } ?? 0
        while position < regions.count, regions[position].box.maxX <= line.box.minX { position += 1 }
        return position
    }

    /// Linie na tej samej wysokości tworzą jeden wiersz, od lewej do prawej.
    static func rows(of lines: [TextLine]) -> [[TextLine]] {
        var rows: [[TextLine]] = []
        for line in lines.sorted(by: { $0.box.midY > $1.box.midY }) {
            if let first = rows.last?.first, abs(first.box.midY - line.box.midY) < min(first.box.height, line.box.height) * 0.5 {
                rows[rows.count - 1].append(line)
            } else {
                rows.append([line])
            }
        }
        return rows.map { $0.sorted { $0.box.minX < $1.box.minX } }
    }

    /// Tekst z zachowanym podziałem na wiersze.
    static func text(of lines: [TextLine]) -> String {
        rows(of: lines)
            .map { $0.map { $0.text.trimmingCharacters(in: .whitespaces) }.joined(separator: " ") }
            .joined(separator: "\n")
    }

    /// Analiza układu łączy czasem śródtytuł z akapitem pod nim. Rozdziela je zmiana fontu.
    private static func paragraphs(from lines: [TextLine]) -> [PageBlock] {
        var groups: [[TextLine]] = []
        for row in rows(of: lines) {
            if let previous = groups.last?.last, isSameFont(previous, row[0]) {
                groups[groups.count - 1] += row
            } else {
                groups.append(row)
            }
        }
        return groups.map { .paragraph($0) }
    }

    private static func isSameFont(_ first: TextLine, _ second: TextLine) -> Bool {
        let ratio = max(first.fontSize, second.fontSize) / max(min(first.fontSize, second.fontSize), 1)
        return ratio < (first.isEstimated ? 1.35 : 1.15) && first.isBold == second.isBold
    }

    // MARK: Listy

    private static func list(from lines: [TextLine], items: [CGRect]) -> PageBlock {
        var assigned: [[TextLine]] = Array(repeating: [], count: items.count)
        for line in lines {
            guard let nearest = items.indices.min(by: {
                verticalDistance(line.box, items[$0]) < verticalDistance(line.box, items[$1])
            }) else { return .paragraph(lines) }
            assigned[nearest].append(line)
        }
        // Wcięcia bliższe niż 8 pt to ten sam poziom.
        var indents: [CGFloat] = []
        let starts = assigned.map { $0.map(\.box.minX).min() ?? 0 }
        for start in zip(starts, assigned).filter({ !$0.1.isEmpty }).map(\.0).sorted() where start - (indents.last ?? -100) > 8 {
            indents.append(start)
        }
        return .list(zip(starts, assigned).compactMap { start, lines in
            guard !lines.isEmpty else { return nil }
            var rows = rows(of: lines)
            let number = removeMarker(from: &rows[0])
            return .init(level: (indents.lastIndex { $0 <= start }) ?? 0, number: number, lines: rows.flatMap(\.self))
        })
    }

    private static func removeMarker(from row: inout [TextLine]) -> String? {
        // Punktor bywa osobną linią obok tekstu.
        let bullet = /^\s*[•◦▪▫‣●○■□·∙–—\-*\u{F0A7}\u{F0B7}](\s+|$)/
        let number = /^\s*(\(?(?:\d{1,3}(?:\.\d{1,3})*|[A-Za-z]|[ivxIVX]{1,5})[.)])(\s+|$)/
        var found: String?
        if let match = row[0].text.firstMatch(of: number) {
            found = String(match.1)
            row[0].text.removeSubrange(match.range)
        } else if let match = row[0].text.firstMatch(of: bullet) {
            row[0].text.removeSubrange(match.range)
        }
        if row[0].text.isEmpty, row.count > 1 { row.removeFirst() }
        return found
    }

    // MARK: Tabele

    private static func table(from lines: [TextLine], rows: [[CGRect]]) -> PageBlock {
        var cells: [[[TextLine]]] = rows.map { $0.map { _ in [] } }
        let positions = rows.indices.flatMap { row in rows[row].indices.map { (row: row, column: $0) } }
        for line in lines {
            guard let nearest = positions.min(by: {
                distance(line.box, rows[$0.row][$0.column]) < distance(line.box, rows[$1.row][$1.column])
            }) else { return .paragraph(lines) }
            cells[nearest.row][nearest.column].append(line)
        }
        return .table(cells.map { $0.map { text(of: $0) } })
    }

    // MARK: Geometria

    private static func overlap(of line: CGRect, with region: CGRect) -> CGFloat {
        let common = line.intersection(region)
        guard !common.isNull, line.width > 0, line.height > 0 else { return 0 }
        return common.width * common.height / (line.width * line.height)
    }

    private static func sharesColumn(_ first: CGRect, _ second: CGRect) -> Bool {
        min(first.maxX, second.maxX) > max(first.minX, second.minX)
    }

    private static func verticalDistance(_ line: CGRect, _ item: CGRect) -> CGFloat {
        max(item.minY - line.midY, line.midY - item.maxY, 0)
    }

    private static func distance(_ line: CGRect, _ cell: CGRect) -> CGFloat {
        hypot(max(cell.minX - line.midX, line.midX - cell.maxX, 0), verticalDistance(line, cell))
    }
}
