import Foundation

/// Wybór stron dokumentu. Indeksy liczone od zera.
public enum PageSelection: Sendable, Equatable {
    case all
    case indices(Set<Int>)

    /// Czyta zapis użytkownika, np. "1-3, 5". Strony liczone od 1.
    /// Zwraca `nil`, gdy zapis jest pusty, niepoprawny albo wykracza poza dokument.
    public init?(parsing text: String, pageCount: Int) {
        var indices = Set<Int>()
        for part in text.split(separator: ",", omittingEmptySubsequences: false) {
            guard let match = part.wholeMatch(of: /\s*(\d+)(?:\s*[-–]\s*(\d+))?\s*/),
                  let first = Int(match.1),
                  let last = match.2.map({ Int($0) }) ?? first,
                  first >= 1, first <= last, last <= pageCount
            else { return nil }
            indices.formUnion((first - 1)..<last)
        }
        self = .indices(indices)
    }

    public func resolved(pageCount: Int) -> [Int] {
        switch self {
        case .all: Array(0..<pageCount)
        case .indices(let indices): indices.filter { (0..<pageCount).contains($0) }.sorted()
        }
    }

    /// Zapis w formacie przyjmowanym przez `init(parsing:pageCount:)`. Dla `.all` pusty.
    public var text: String {
        guard case .indices(let indices) = self else { return "" }
        var ranges: [ClosedRange<Int>] = []
        for page in indices.map({ $0 + 1 }).sorted() {
            if let last = ranges.last, last.upperBound + 1 == page {
                ranges[ranges.count - 1] = last.lowerBound...page
            } else {
                ranges.append(page...page)
            }
        }
        return ranges
            .map { $0.count == 1 ? "\($0.lowerBound)" : "\($0.lowerBound)-\($0.upperBound)" }
            .joined(separator: ", ")
    }
}
