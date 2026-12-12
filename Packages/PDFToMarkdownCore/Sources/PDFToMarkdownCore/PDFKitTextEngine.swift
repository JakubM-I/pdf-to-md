import Foundation
import PDFKit

/// Pierwsza, najprostsza implementacja: tekst warstwy PDF przez PDFKit,
/// bez rozpoznawania struktury. Punkt odniesienia dla kolejnych silników.
public struct PDFKitTextEngine: ConversionEngine {
    public init() {}

    public func convert(
        _ fileURL: URL,
        options: ConversionOptions,
        password: String?,
        onProgress: @Sendable (_ completed: Int, _ total: Int) -> Void
    ) async throws -> ConversionResult {
        guard let document = PDFDocument(url: fileURL) else {
            throw ConversionError.cannotOpenDocument(fileURL)
        }
        if document.isLocked {
            guard let password else { throw ConversionError.documentIsLocked }
            guard document.unlock(withPassword: password) else { throw ConversionError.wrongPassword }
        }

        let indices = options.pages.resolved(pageCount: document.pageCount)
        // Paginę widać dopiero na tle całego dokumentu, więc przy jej usuwaniu
        // czytamy wszystkie strony, także te spoza wybranego zakresu.
        let indicesToRead = options.removeHeadersAndFooters ? Array(0..<document.pageCount) : indices
        var texts: [Int: String] = [:]
        for (position, index) in indicesToRead.enumerated() {
            try Task.checkCancellation()
            texts[index] = autoreleasepool { document.page(at: index)?.string } ?? ""
            onProgress(position + 1, indicesToRead.count)
        }

        if options.removeHeadersAndFooters {
            let cleaned = RunningHeaders.remove(from: indicesToRead.map { texts[$0] ?? "" })
            texts = Dictionary(uniqueKeysWithValues: zip(indicesToRead, cleaned))
        }

        return ConversionResult(pages: indices.map {
            ConvertedPage(index: $0, markdown: TextCleanup.apply(to: texts[$0] ?? "", options: options))
        })
    }
}
