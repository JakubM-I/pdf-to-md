import AppKit
import PDFKit
import PDFToMarkdownCore

@MainActor @Observable
final class AppModel {
    private(set) var items: [QueueItem] = []
    var selectedID: QueueItem.ID?
    var isImporting = false
    var isExporting = false
    var importError: String?

    @ObservationIgnored private let engine: any ConversionEngine
    @ObservationIgnored private var runner: Task<Void, Never>?

    init(engine: any ConversionEngine = VisionEngine()) {
        self.engine = engine
        // Pierwsze wczytanie modelu bywa długie, więc zaczynamy, zanim użytkownik doda pliki.
        Task(priority: .utility) { await engine.prepare() }
    }

    var selectedItem: QueueItem? { items.first { $0.id == selectedID } }
    var readyItems: [QueueItem] { items.filter(\.isReady) }
    var hasWaitingItems: Bool { items.contains { $0.status == .waiting } }

    // MARK: Kolejka

    func add(_ urls: [URL]) {
        var rejected: [String] = []
        var firstAdded: QueueItem.ID?
        for url in urls {
            if let existing = items.first(where: { $0.url.standardizedFileURL == url.standardizedFileURL }) {
                firstAdded = firstAdded ?? existing.id
                continue
            }
            let hasSecurityScope = url.startAccessingSecurityScopedResource()
            guard let document = PDFDocument(url: url) else {
                if hasSecurityScope { url.stopAccessingSecurityScopedResource() }
                rejected.append(url.lastPathComponent)
                continue
            }
            let item = QueueItem(
                url: url,
                pageCount: document.pageCount,
                status: document.isLocked ? .locked(wrongPassword: false) : .waiting,
                hasSecurityScope: hasSecurityScope
            )
            items.append(item)
            firstAdded = firstAdded ?? item.id
        }
        if let firstAdded { selectedID = firstAdded }
        if !rejected.isEmpty {
            importError = "Nie udało się otworzyć jako PDF: \(rejected.joined(separator: ", "))."
        }
    }

    func remove(_ item: QueueItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items.remove(at: index)
        item.status = .waiting
        item.releaseFile()
        if selectedID == item.id {
            selectedID = items.isEmpty ? nil : items[min(index, items.count - 1)].id
        }
    }

    func unlock(_ item: QueueItem, password: String) {
        guard let document = PDFDocument(url: item.url), document.unlock(withPassword: password) else {
            item.status = .locked(wrongPassword: true)
            return
        }
        item.password = password
        item.pageCount = document.pageCount
        item.status = .waiting
    }

    // MARK: Konwersja

    func convertWaiting() {
        items.filter { $0.status == .waiting }.forEach(convert)
    }

    func convert(_ item: QueueItem) {
        item.status = .queued
        item.work?.cancel()
        guard runner == nil else { return }
        runner = Task {
            while let next = items.first(where: { $0.status == .queued }) {
                await run(next)
            }
            runner = nil
        }
    }

    func stop(_ item: QueueItem) {
        item.status = .waiting
        item.pages = []
        item.work?.cancel()
    }

    private func run(_ item: QueueItem) async {
        item.status = .running(completed: 0, total: item.pageCount)
        let (progress, continuation) = AsyncStream.makeStream(
            of: (completed: Int, total: Int).self, bufferingPolicy: .bufferingNewest(1)
        )
        let work = Task { [engine, url = item.url, options = item.options, password = item.password] in
            defer { continuation.finish() }
            return try await engine.convert(url, options: options, password: password) {
                continuation.yield((completed: $0, total: $1))
            }
        }
        item.work = work
        for await step in progress {
            guard case .running = item.status else { break }
            item.status = .running(completed: step.completed, total: step.total)
        }
        let result = await work.result

        // Zatrzymanie albo zmiana opcji w trakcie ustawia inny stan, więc ten wynik jest nieaktualny.
        guard case .running = item.status else { return }
        switch result {
        case .success(let result):
            item.discardEdits()
            item.pages = result.pages
            item.status = .done
        case .failure(let error):
            item.pages = []
            item.status = switch error {
            case ConversionError.documentIsLocked: .locked(wrongPassword: false)
            case ConversionError.wrongPassword: .locked(wrongPassword: true)
            case ConversionError.cannotOpenDocument: .failed("Nie można otworzyć pliku. Mógł zostać przeniesiony albo usunięty.")
            default: .failed(error.localizedDescription)
            }
        }
    }

    // MARK: Opcje

    func setOptions(_ options: ConversionOptions, for item: QueueItem) {
        guard options != item.shownOptions else { return }
        if item.isEdited {
            item.pendingOptions = options == item.options ? nil : options
        } else {
            item.options = options
            reconvertIfNeeded(item)
        }
    }

    /// Stosuje zakres wpisany w inspektorze. Niepoprawny zapis niczego nie zmienia.
    func applyPageRange(of item: QueueItem) {
        var options = item.shownOptions
        if item.usesPageRange, !item.pageRangeText.isEmpty {
            guard let pages = PageSelection(parsing: item.pageRangeText, pageCount: item.pageCount) else { return }
            options.pages = pages
        } else {
            options.pages = .all
        }
        setOptions(options, for: item)
    }

    func acceptPendingOptions(of item: QueueItem) {
        guard let options = item.pendingOptions else { return }
        item.pendingOptions = nil
        item.discardEdits()
        item.options = options
        reconvertIfNeeded(item)
    }

    func keepEdits(of item: QueueItem) {
        item.pendingOptions = nil
        item.pageRangeText = item.options.pages.text
        item.usesPageRange = item.options.pages != .all
    }

    private func reconvertIfNeeded(_ item: QueueItem) {
        switch item.status {
        case .done, .running, .failed: convert(item)
        case .waiting, .queued, .locked: break
        }
    }

    // MARK: Wynik

    func copySelectedMarkdown() {
        guard let item = selectedItem, item.isReady else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(item.markdown, forType: .string)
    }
}
