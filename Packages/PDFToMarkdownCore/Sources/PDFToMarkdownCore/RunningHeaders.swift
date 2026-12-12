import Foundation

/// Usuwa żywą paginę: linie powtarzające się na brzegach kolejnych stron.
public enum RunningHeaders {
    /// Ile niepustych linii od góry i od dołu strony bierzemy pod uwagę.
    private static let edgeDepth = 2
    private static let minimumRepeats = 3

    public static func remove(from pages: [String]) -> [String] {
        let pageLines = pages.map { $0.components(separatedBy: .newlines) }
        let removed = runningLines(in: Array(pageLines.enumerated()))
        return pageLines.enumerated().map { page, lines in
            lines.enumerated()
                .filter { removed[page]?.contains($0.offset) != true }
                .map(\.element)
                .joined(separator: "\n")
        }
    }

    /// Wersja dla linii z położeniem: o kolejności decyduje miejsce na stronie, a nie zapis w pliku.
    static func remove(from pages: [Int: [TextLine]]) -> [Int: [TextLine]] {
        let rows = pages.mapValues { PageLayout.rows(of: $0) }
        let removed = runningLines(in: rows.map { page, rows in
            (offset: page, element: rows.map { $0.map(\.text).joined(separator: " ") })
        })
        return Dictionary(uniqueKeysWithValues: rows.map { page, rows in
            (page, rows.enumerated().filter { removed[page]?.contains($0.offset) != true }.flatMap { index, row in
                // Numer strony poznajemy po treści, także w dokumencie z jedną stroną.
                index < edgeDepth || index >= rows.count - edgeDepth ? row.filter { !isPageNumber($0.text) } : row
            })
        })
    }

    private static func isPageNumber(_ text: String) -> Bool {
        text.wholeMatch(of: /\s*(?:strona|str\.|page)\s*\d+\s*(?:(?:z|of|\/)\s*\d+)?\s*/.ignoresCase()) != nil
    }

    private static func runningLines(in pages: [(offset: Int, element: [String])]) -> [Int: Set<Int>] {
        let top = repeatedKeys(in: pages, edge: topEdge)
        let bottom = repeatedKeys(in: pages, edge: bottomEdge)
        return Dictionary(uniqueKeysWithValues: pages.map { page, lines in
            (page, Set(
                topEdge(lines).filter { top.contains(key(for: lines[$0], page: page)) }
                    + bottomEdge(lines).filter { bottom.contains(key(for: lines[$0], page: page)) }
            ))
        })
    }

    private static func repeatedKeys(in pages: [(offset: Int, element: [String])], edge: ([String]) -> [Int]) -> Set<String> {
        var counts: [String: Int] = [:]
        for (page, lines) in pages {
            for key in Set(edge(lines).map { key(for: lines[$0], page: page) }) {
                counts[key, default: 0] += 1
            }
        }
        // Pagina musi być na większości stron. Pojedyncze powtórzenia to zwykła treść.
        return Set(counts.filter { $0.value >= minimumRepeats && $0.value * 2 > pages.count }.keys)
    }

    private static func topEdge(_ lines: [String]) -> [Int] {
        Array(filledLines(lines).prefix(edgeDepth))
    }

    private static func bottomEdge(_ lines: [String]) -> [Int] {
        Array(filledLines(lines).suffix(edgeDepth))
    }

    private static func filledLines(_ lines: [String]) -> [Int] {
        lines.indices.filter { !lines[$0].trimmingCharacters(in: .whitespaces).isEmpty }
    }

    /// Pierwszą liczbę zamienia na jej odległość od numeru strony, więc "Strona 3 z 9"
    /// i "Strona 4 z 9" dają ten sam klucz, a liczby niezależne od strony różne.
    private static func key(for line: String, page: Int) -> String {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard let match = trimmed.firstMatch(of: /\d+/), let number = Int(match.output) else { return trimmed }
        return trimmed.replacingCharacters(in: match.range, with: "{\(number - page)}")
    }
}
