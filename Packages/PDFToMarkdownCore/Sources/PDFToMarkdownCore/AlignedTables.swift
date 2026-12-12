import CoreGraphics
import Foundation

/// Tabele bez ramek, których Vision nie zgłasza. Rozpoznajemy je po wierszach z wyrównanymi kolumnami.
enum AlignedTables {
    /// Tabele w liniach, od góry strony.
    static func find(in lines: [TextLine]) -> [LayoutRegion] {
        let rows = PageLayout.rows(of: lines).map(cells)
        var tables: [LayoutRegion] = []
        var start = 0
        while start < rows.count {
            if let (table, end) = table(from: rows, startingAt: start) {
                tables.append(table)
                start = end
            } else {
                start += 1
            }
        }
        return tables
    }

    /// Skleja sąsiadów bez wyraźnego odstępu, np. liczbę i indeks górny za nią.
    private static func cells(of row: [TextLine]) -> [TextLine] {
        row.reduce(into: []) { cells, line in
            if let last = cells.last, line.box.minX - last.box.maxX < max(last.fontSize, line.fontSize) {
                cells[cells.count - 1].text += " " + line.text
                cells[cells.count - 1].box = last.box.union(line.box)
            } else {
                cells.append(line)
            }
        }
    }

    private static func table(from rows: [[TextLine]], startingAt start: Int) -> (LayoutRegion, end: Int)? {
        let first = rows[start]
        let isAmountList = first.count == 2 && isAmount(first[1])
        guard first.count >= 3 || isAmountList else { return nil }

        var columns = first.map { $0.box.minX...$0.box.maxX }
        var tableRows = [first]
        var fullRows = 1
        var end = start + 1
        while end < rows.count {
            let row = rows[end]
            let last = tableRows[tableRows.count - 1]
            let gap = bottom(of: last) - (row.map(\.box.maxY).max() ?? 0), height = row[0].box.height
            guard gap < height * 2.5, let widened = fit(row, into: columns) else { break }
            if row.count == 1 {
                // Dalszy ciąg tekstu w komórce.
                guard fullRows > 1, gap < height * 0.8 else { break }
                tableRows[tableRows.count - 1] += row
            } else {
                guard !isAmountList || (row.count == 2 && isAmount(row[1])) else { break }
                if row.count >= 3 || isAmountList { fullRows += 1 }
                tableRows.append(row)
            }
            columns = widened
            end += 1
        }
        guard fullRows > 1, isAmountList || !isProse(tableRows) else { return nil }

        let cells = tableRows.map { row in
            let box = row.map(\.box).reduce(row[0].box) { $0.union($1) }
            return columns.map { CGRect(x: $0.lowerBound, y: box.minY, width: $0.upperBound - $0.lowerBound, height: box.height) }
        }
        let box = cells.joined().reduce(cells[0][0]) { $0.union($1) }
        return (.table(box, rows: cells), end)
    }

    /// Każda komórka musi trafić w dokładnie jedną kolumnę. Zwraca kolumny poszerzone o ten wiersz.
    private static func fit(_ row: [TextLine], into columns: [ClosedRange<CGFloat>]) -> [ClosedRange<CGFloat>]? {
        var widened = columns
        for cell in row {
            let range = cell.box.minX...cell.box.maxX
            let hits = columns.indices.filter { columns[$0].overlaps(range) }
            guard hits.count == 1 else { return nil }
            let column = widened[hits[0]]
            widened[hits[0]] = min(column.lowerBound, range.lowerBound)...max(column.upperBound, range.upperBound)
        }
        return zip(widened, widened.dropFirst()).allSatisfy { $0.upperBound < $1.lowerBound } ? widened : nil
    }

    /// Szpalty gazetowe też są wyrównane, ale mają długie wiersze we wszystkich kolumnach.
    private static func isProse(_ rows: [[TextLine]]) -> Bool {
        let lengths = rows.flatMap { $0.dropFirst() }.map(\.text.count).sorted()
        return lengths[lengths.count / 2] > 25
    }

    /// Kwota, liczba albo procent, ewentualnie z krótką jednostką.
    private static func isAmount(_ line: TextLine) -> Bool {
        line.text.contains(where: \.isNumber) && line.text.count(where: \.isLetter) <= 3 && line.text.count <= 20
    }

    private static func bottom(of row: [TextLine]) -> CGFloat {
        row.map(\.box.minY).min() ?? 0
    }
}
