import Foundation

/// Silnik zamieniający dokument PDF na Markdown.
///
/// Aplikacja zna tylko ten protokół, więc implementację (PDFKit, Vision,
/// Foundation Models albo zewnętrzny proces) można wymienić bez zmian w UI.
public protocol ConversionEngine: Sendable {
    /// - Parameters:
    ///   - password: hasło do chronionego dokumentu albo `nil`.
    ///   - onProgress: wywoływane po każdej stronie z liczbą stron gotowych i wszystkich.
    func convert(
        _ fileURL: URL,
        options: ConversionOptions,
        password: String?,
        onProgress: @Sendable (_ completed: Int, _ total: Int) -> Void
    ) async throws -> ConversionResult
}

extension ConversionEngine {
    public func convert(_ fileURL: URL, options: ConversionOptions) async throws -> ConversionResult {
        try await convert(fileURL, options: options, password: nil, onProgress: { _, _ in })
    }
}

public struct ConversionOptions: Sendable, Equatable {
    /// Strony do konwersji.
    public var pages: PageSelection
    /// Usuwanie nagłówków, stopek i numerów powtarzających się na kolejnych stronach.
    public var removeHeadersAndFooters: Bool
    /// Łączenie wyrazów przeniesionych łącznikiem na końcu linii ("kon-\nwersja").
    public var joinHyphenatedWords: Bool
    /// Zamiana twardych złamań linii wewnątrz akapitu na spacje.
    public var unwrapHardLineBreaks: Bool

    public init(
        pages: PageSelection = .all,
        removeHeadersAndFooters: Bool = true,
        joinHyphenatedWords: Bool = true,
        unwrapHardLineBreaks: Bool = true
    ) {
        self.pages = pages
        self.removeHeadersAndFooters = removeHeadersAndFooters
        self.joinHyphenatedWords = joinHyphenatedWords
        self.unwrapHardLineBreaks = unwrapHardLineBreaks
    }
}

public struct ConvertedPage: Sendable, Equatable, Identifiable {
    /// Indeks strony w dokumencie, liczony od zera.
    public var index: Int
    public var markdown: String

    public var id: Int { index }

    public init(index: Int, markdown: String) {
        self.index = index
        self.markdown = markdown
    }
}

public struct ConversionResult: Sendable, Equatable {
    public var pages: [ConvertedPage]

    public init(pages: [ConvertedPage]) {
        self.pages = pages
    }

    public var markdown: String {
        pages.map(\.markdown).filter { !$0.isEmpty }.joined(separator: "\n\n")
    }
}

public enum ConversionError: Error, Equatable {
    case cannotOpenDocument(URL)
    case documentIsLocked
    case wrongPassword
}
