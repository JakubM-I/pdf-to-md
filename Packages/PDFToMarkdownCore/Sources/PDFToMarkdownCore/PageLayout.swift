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
    /// Miejsce w tekście strony PDF. Linie z OCR go nie mają.
    var range: NSRange?
}

/// Fragment strony wskazany przez analizę układu, w kolejności czytania.
enum LayoutRegion: Equatable {
    case paragraph(CGRect)
    case list(CGRect, items: [CGRect])
    case table(CGRect, rows: [[CGRect]])
    /// `link` to gotowy odnośnik Markdown.
    case image(CGRect, link: String)

    var box: CGRect {
        switch self {
        case .paragraph(let box), .list(let box, _), .table(let box, _), .image(let box, _): box
        }
    }
}

/// Treść strony po przypisaniu linii do fragmentów układu.
enum PageBlock: Equatable {
    case paragraph([TextLine])
    case list([ListItem])
    case table([[String]])
    case image(String)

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
    /// - Parameter images: obrazy w kolejności czytania.
    static func blocks(lines: [TextLine], regions: [LayoutRegion], images: [(box: CGRect, link: String)] = []) -> [PageBlock] {
        var lines = lines
        var regions = addingAlignedTables(to: regions, lines: lines)
        for image in images {
            let isInsideStructure = regions.contains { region in
                switch region {
                case .table, .list: region.box.contains(image.box.center)
                case .paragraph, .image: false
                }
            }
            if isInsideStructure {
                // Obraz w komórce albo punkcie listy zachowuje się jak linia tekstu.
                lines.append(TextLine(text: image.link, box: image.box, fontSize: 12, isEstimated: true))
            } else {
                regions = inserting(.image(image.box, link: image.link), into: regions)
            }
        }
        var assigned: [[TextLine]] = Array(repeating: [], count: regions.count)
        var missed: [TextLine] = []
        for line in lines {
            // Przy remisie wygrywa tabela, bo fragment akapitu bywa szerszy niż jego treść.
            let overlaps = regions.map { region -> CGFloat in
                let overlap = overlap(of: line.box, with: region.box)
                return switch region {
                case .table: overlap * 1.1
                case .image: 0
                case .paragraph, .list: overlap
                }
            }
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
            } else if let index = regions.indices.first(where: { continuesLastItem(of: regions[$0], assigned[$0], with: line) }),
                      case .list(let box, let items) = regions[index] {
                assigned[index].append(line)
                regions[index] = .list(box.union(line.box), items: items)
            } else {
                let position = position(of: line.box, in: regions)
                regions.insert(.paragraph(line.box), at: position)
                assigned.insert([line], at: position)
            }
        }
        // Analiza układu oddaje czasem końcówkę ostatniego punktu jako osobny akapit.
        for index in regions.indices.dropFirst() {
            guard case .paragraph = regions[index], let first = rows(of: assigned[index]).first?.first,
                  continuesLastItem(of: regions[index - 1], assigned[index - 1], with: first) else { continue }
            assigned[index - 1] += assigned[index]
            assigned[index] = []
        }
        let blocks = zip(regions, assigned).flatMap { region, lines -> [PageBlock] in
            if case .image(_, let link) = region { return [.image(link)] }
            guard !lines.isEmpty else { return [] }
            return switch region {
            case .paragraph: paragraphs(from: lines)
            case .list(_, let items): [list(from: lines, items: items)]
            case .table(_, let rows): [table(from: lines, rows: rows)]
            case .image: []
            }
        }
        return joinRows(blocks)
    }

    /// Etykieta i wartość obok siebie to dla analizy układu dwa akapity. Zostają w jednym wierszu.
    private static func joinRows(_ blocks: [PageBlock]) -> [PageBlock] {
        blocks.reduce(into: []) { result, block in
            if case .paragraph(let next) = block, case .paragraph(let previous)? = result.last,
               isSameFont(previous[0], next[0]), rows(of: previous + next).count == 1 {
                result[result.count - 1] = .paragraph(previous + next)
            } else {
                result.append(block)
            }
        }
    }

    private static func addingAlignedTables(to regions: [LayoutRegion], lines: [TextLine]) -> [LayoutRegion] {
        let structures = regions.filter { if case .paragraph = $0 { false } else { true } }
        let free = lines.filter { line in !structures.contains { overlap(of: line.box, with: $0.box) > 0.3 } }
        var regions = regions
        for table in AlignedTables.find(in: free) {
            let box = table.box
            regions.removeAll { if case .paragraph(let paragraph) = $0 { box.contains(paragraph.center) } else { false } }
            regions = inserting(table, into: regions)
        }
        return regions
    }

    private static func inserting(_ region: LayoutRegion, into regions: [LayoutRegion]) -> [LayoutRegion] {
        let box = region.box
        if regions.contains(where: { $0.box.minY < box.maxY && $0.box.maxY > box.minY }) {
            var regions = regions
            regions.insert(region, at: position(of: box, in: regions))
            return regions
        }
        // Obok nic nie ma, więc fragment dzieli stronę na część nad nim i pod nim.
        return regions.filter { $0.box.midY > box.midY } + [region] + regions.filter { $0.box.midY <= box.midY }
    }

    /// Czy linia jest dalszym ciągiem ostatniego punktu: tuż pod nim i wcięta względem punktora.
    private static func continuesLastItem(of region: LayoutRegion, _ lines: [TextLine], with line: TextLine) -> Bool {
        guard case .list = region, let start = lines.map(\.box.minX).min(), line.box.minX > start + 3 else { return false }
        return continues(.paragraph(region.box), lines, with: line)
    }

    /// Czy linia leży tuż pod ostatnią linią akapitu, w tej samej kolumnie.
    private static func continues(_ region: LayoutRegion, _ lines: [TextLine], with line: TextLine) -> Bool {
        guard case .paragraph = region, let last = lines.min(by: { $0.box.minY < $1.box.minY }) else { return false }
        return sharesColumn(last.box, line.box) && isSameFont(last, line)
            && last.box.minY > line.box.minY && last.box.minY - line.box.maxY < line.box.height * 0.8
    }

    /// Miejsce za wszystkimi fragmentami powyżej w tej samej kolumnie, ale po kolumnach z lewej strony.
    private static func position(of box: CGRect, in regions: [LayoutRegion]) -> Int {
        let above = regions.lastIndex { $0.box.minY >= box.midY && sharesColumn($0.box, box) }
        var position = above.map { $0 + 1 } ?? 0
        while position < regions.count {
            let next = regions[position]
            // Tabela leżąca wyżej zwykle zamyka część strony, nawet jeśli jest węższa.
            let isTableAbove = if case .table = next { next.box.minY >= box.midY } else { false }
            guard next.box.maxX <= box.minX || isTableAbove else { break }
            position += 1
        }
        return position
    }

    /// Linie na tej samej wysokości tworzą jeden wiersz, od lewej do prawej.
    static func rows(of lines: [TextLine]) -> [[TextLine]] {
        var rows: [[TextLine]] = []
        for line in lines.sorted(by: { $0.box.midY > $1.box.midY }) {
            if let first = rows.last?.first, isSameRow(first.box, line.box) {
                rows[rows.count - 1].append(line)
            } else {
                rows.append([line])
            }
        }
        return rows.map { $0.sorted { $0.box.minX < $1.box.minX } }
    }

    /// Indeks górny jest niższy i leży wyżej, więc liczy się wspólna wysokość, a nie środek.
    private static func isSameRow(_ first: CGRect, _ second: CGRect) -> Bool {
        min(first.maxY, second.maxY) - max(first.minY, second.minY) > min(first.height, second.height) * 0.5
    }

    /// Tekst z zachowanym podziałem na wiersze.
    static func text(of lines: [TextLine]) -> String {
        rows(of: lines)
            .map { row in
                row.enumerated().map { index, line in
                    // PDF bywa pocięty w środku zdania, np. przed kropką po przypisie.
                    let isGlued = index > 0 && !line.isEstimated && line.box.minX - row[index - 1].box.maxX < line.fontSize * 0.1
                    return (index == 0 || isGlued ? "" : " ") + line.text.trimmingCharacters(in: .whitespaces)
                }.joined()
            }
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
