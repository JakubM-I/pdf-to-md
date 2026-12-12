import Foundation
import PDFToMarkdownCore

/// Plik w kolejce razem z opcjami, wynikiem i ręcznymi poprawkami.
@MainActor @Observable
final class QueueItem: Identifiable {
    enum Status: Equatable {
        case waiting
        case queued
        case running(completed: Int, total: Int)
        case done
        case locked(wrongPassword: Bool)
        case failed(String)
    }

    let id = UUID()
    let url: URL
    var pageCount: Int
    var status: Status
    var password: String?

    var options = ConversionOptions()
    /// Opcje wybrane, gdy plik ma poprawki. Czekają na decyzję użytkownika.
    var pendingOptions: ConversionOptions?
    var usesPageRange = false
    var pageRangeText = ""

    var pages: [ConvertedPage] = []
    /// Poprawiony tekst stron, według indeksu strony.
    private(set) var edits: [Int: String] = [:]

    @ObservationIgnored var work: Task<ConversionResult, Error>?
    @ObservationIgnored private let hasSecurityScope: Bool

    init(url: URL, pageCount: Int, status: Status, hasSecurityScope: Bool) {
        self.url = url
        self.pageCount = pageCount
        self.status = status
        self.hasSecurityScope = hasSecurityScope
    }

    var name: String { url.lastPathComponent }
    var baseName: String { url.deletingPathExtension().lastPathComponent }
    var isEdited: Bool { !edits.isEmpty }
    var shownOptions: ConversionOptions { pendingOptions ?? options }
    /// Czy konwersja znalazła tekst. Nie zależy od poprawek, żeby skasowanie całej treści dało się cofnąć.
    var hasText: Bool { pages.contains { !$0.markdown.isEmpty } }
    /// Czy wynik można skopiować i wyeksportować.
    var isReady: Bool { status == .done && hasText }

    var isPageRangeInvalid: Bool {
        usesPageRange && !pageRangeText.isEmpty && PageSelection(parsing: pageRangeText, pageCount: pageCount) == nil
    }

    var markdown: String {
        pages.map { text(of: $0) }.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    var images: [ExtractedImage] { pages.flatMap(\.images) }

    var statusText: String {
        switch status {
        case .waiting: "Oczekuje"
        case .queued: "W kolejce"
        case .running(let completed, let total): "Strona \(completed) z \(total)"
        case .done where !hasText: "Brak tekstu"
        case .done: isEdited ? "\(Plural.pages(pageCount)), z poprawkami" : Plural.pages(pageCount)
        case .locked: "Chroniony hasłem"
        case .failed: "Błąd konwersji"
        }
    }

    func text(of page: ConvertedPage) -> String {
        edits[page.index] ?? page.markdown
    }

    func setText(_ text: String, of page: ConvertedPage) {
        edits[page.index] = text == page.markdown ? nil : text
    }

    func discardEdits() {
        edits = [:]
    }

    func releaseFile() {
        work?.cancel()
        if hasSecurityScope { url.stopAccessingSecurityScopedResource() }
    }
}
