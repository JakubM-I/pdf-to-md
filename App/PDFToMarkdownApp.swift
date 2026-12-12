import SwiftUI

@main
struct PDFToMarkdownApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate

    private var model: AppModel { appDelegate.model }

    var body: some Scene {
        Window("PDF to Markdown", id: "main") {
            ContentView()
                .environment(model)
                .frame(minWidth: 1000, minHeight: 560)
        }
        .defaultWindowPlacement { _, context in
            // Na małym ekranie okno ma się zmieścić w całości.
            let available = context.defaultDisplay.visibleRect.size
            return WindowPlacement(size: CGSize(width: min(1280, available.width), height: min(800, available.height)))
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Dodaj pliki…") { model.isImporting = true }
                    .keyboardShortcut("o")
                Divider()
                Button("Konwertuj oczekujące") { model.convertWaiting() }
                    .keyboardShortcut("r")
                    .disabled(!model.hasWaitingItems)
                Button("Eksportuj…") { model.isExporting = true }
                    .keyboardShortcut("e")
                    .disabled(model.readyItems.isEmpty)
            }
            CommandGroup(after: .pasteboard) {
                Button("Kopiuj Markdown") { model.copySelectedMarkdown() }
                    .keyboardShortcut("c", modifiers: [.command, .shift])
                    .disabled(model.selectedItem?.isReady != true)
            }
        }
    }
}

/// Odbiera pliki otwierane z Findera i upuszczane na ikonę w Docku.
/// `onOpenURL` w scenie `Window` przekazuje tylko pierwszy z nich.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()

    func application(_ application: NSApplication, open urls: [URL]) {
        model.add(urls)
    }

    /// Przy działającej aplikacji pliki odbieramy sami: SwiftUI zamyka wtedy okno i otwiera je od nowa.
    /// Pliki, od których aplikacja się uruchamia, przychodzą wcześniej, przez `application(_:open:)`.
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSAppleEventManager.shared().setEventHandler(
            self,
            andSelector: #selector(openDocuments(_:reply:)),
            forEventClass: AEEventClass(kCoreEventClass),
            andEventID: AEEventID(kAEOpenDocuments)
        )
    }

    @objc private func openDocuments(_ event: NSAppleEventDescriptor, reply: NSAppleEventDescriptor) {
        guard let list = event.paramDescriptor(forKeyword: keyDirectObject) else { return }
        let files = list.numberOfItems > 0 ? (1...list.numberOfItems).compactMap(list.atIndex) : [list]
        model.add(files.compactMap(\.fileURLValue))
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}
