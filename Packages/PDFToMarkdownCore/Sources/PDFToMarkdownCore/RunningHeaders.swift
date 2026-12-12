import Foundation

/// Usuwa żywą paginę: linie powtarzające się na brzegach kolejnych stron.
public enum RunningHeaders {
    /// Ile niepustych linii od góry i od dołu strony bierzemy pod uwagę.
    private static let edgeDepth = 2
    private static let minimumRepeats = 3

    public static func remove(from pages: [String]) -> [String] {
        let pageLines = pages.map { $0.components(separatedBy: .newlines) }
        let top = repeatedKeys(in: pageLines, edge: topEdge)
        let bottom = repeatedKeys(in: pageLines, edge: bottomEdge)

        return pageLines.enumerated().map { page, lines in
            let removed = Set(
                topEdge(lines).filter { top.contains(key(for: lines[$0], page: page)) }
                    + bottomEdge(lines).filter { bottom.contains(key(for: lines[$0], page: page)) }
            )
            return lines.enumerated()
                .filter { !removed.contains($0.offset) }
                .map(\.element)
                .joined(separator: "\n")
        }
    }

    private static func repeatedKeys(in pages: [[String]], edge: ([String]) -> [Int]) -> Set<String> {
        var counts: [String: Int] = [:]
        for (page, lines) in pages.enumerated() {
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
