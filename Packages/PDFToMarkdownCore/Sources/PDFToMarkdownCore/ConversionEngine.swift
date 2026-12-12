import Foundation

/// Silnik zamieniający dokument PDF na Markdown.
///
/// Aplikacja zna tylko ten protokół, więc implementację (PDFKit, Vision,
/// Foundation Models albo zewnętrzny proces) można wymienić bez zmian w UI.
public protocol ConversionEngine: Sendable {
    /// Przygotowuje silnik z wyprzedzeniem, np. wczytuje model. Można pominąć.
    func prepare() async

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
    public func prepare() async {}

    public func convert(_ fileURL: URL, options: ConversionOptions) async throws -> ConversionResult {
        try await convert(fileURL, options: options, password: nil, onProgress: { _, _ in })
    }
}

public struct ConversionOptions: Sendable, Equatable {
    /// Odczytywanie tekstu z obrazu strony.
    public enum OCRMode: Sendable, CaseIterable {
        /// Tylko na stronach bez warstwy tekstowej.
        case automatic
        case always
        case never
    }

    public enum TableFormat: Sendable, CaseIterable {
        case markdown
        case html
    }

    public enum ImageMode: Sendable, CaseIterable {
        /// Osobne pliki w `_assets` z linkami względnymi.
        case save
        case skip
    }

    /// Strony do konwersji.
    public var pages: PageSelection
    /// Usuwanie nagłówków, stopek i numerów powtarzających się na kolejnych stronach.
    public var removeHeadersAndFooters: Bool
    /// Łączenie wyrazów przeniesionych łącznikiem na końcu linii ("kon-\nwersja").
    public var joinHyphenatedWords: Bool
    /// Zamiana twardych złamań linii wewnątrz akapitu na spacje.
    public var unwrapHardLineBreaks: Bool
    public var ocr: OCRMode
    public var tables: TableFormat
    public var images: ImageMode

    public init(
        pages: PageSelection = .all,
        removeHeadersAndFooters: Bool = true,
        joinHyphenatedWords: Bool = true,
        unwrapHardLineBreaks: Bool = true,
        ocr: OCRMode = .automatic,
        tables: TableFormat = .markdown,
        images: ImageMode = .save
    ) {
        self.pages = pages
        self.removeHeadersAndFooters = removeHeadersAndFooters
        self.joinHyphenatedWords = joinHyphenatedWords
        self.unwrapHardLineBreaks = unwrapHardLineBreaks
        self.ocr = ocr
        self.tables = tables
        self.images = images
    }
}

/// Obraz wycięty ze strony. Markdown odwołuje się do niego przez `path`.
public struct ExtractedImage: Sendable, Equatable {
    public static let folder = "_assets"

    /// Nazwa pliku, niepowtarzalna w dokumencie.
    public var name: String
    public var data: Data

    public var path: String { "\(Self.folder)/\(name)" }

    public init(name: String, data: Data) {
        self.name = name
        self.data = data
    }
}

public struct ConvertedPage: Sendable, Equatable, Identifiable {
    /// Indeks strony w dokumencie, liczony od zera.
    public var index: Int
    public var markdown: String
    public var images: [ExtractedImage]

    public var id: Int { index }

    public init(index: Int, markdown: String, images: [ExtractedImage] = []) {
        self.index = index
        self.markdown = markdown
        self.images = images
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
