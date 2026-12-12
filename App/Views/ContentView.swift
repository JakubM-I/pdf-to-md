import SwiftUI
import UniformTypeIdentifiers

/// Główne okno. Projekt: MagicPath, „Okno główne – widok roboczy” (zob. design/README.md).
struct ContentView: View {
    @Environment(AppModel.self) private var model
    @State private var isDropTargeted = false
    @State private var isInspectorShown = true

    var body: some View {
        @Bindable var model = model

        Group {
            if model.items.isEmpty {
                EmptyStateView(isDropTargeted: isDropTargeted)
            } else {
                workspace
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            model.add(urls)
            return true
        } isTargeted: {
            isDropTargeted = $0
        }
        .fileImporter(isPresented: $model.isImporting, allowedContentTypes: [.pdf], allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls): model.add(urls)
            case .failure(let error): model.importError = error.localizedDescription
            }
        }
        .sheet(isPresented: $model.isExporting) {
            ExportSheet(items: model.items)
        }
        .alert("Nie dodano wszystkich plików", isPresented: Binding(
            get: { model.importError != nil },
            set: { if !$0 { model.importError = nil } }
        )) {
            Button("OK") {}
        } message: {
            Text(model.importError ?? "")
        }
    }

    private var workspace: some View {
        NavigationSplitView {
            QueueSidebar()
                .navigationSplitViewColumnWidth(min: 200, ideal: 240, max: 340)
        } detail: {
            if let item = model.selectedItem {
                DocumentView(item: item)
                    .id(item.id)
                    .navigationTitle(item.name)
                    .navigationSubtitle(item.statusText)
                    .inspector(isPresented: $isInspectorShown) {
                        InspectorView(item: item)
                            .inspectorColumnWidth(min: 260, ideal: 290, max: 360)
                    }
            } else {
                ContentUnavailableView("Wybierz plik z kolejki", systemImage: "doc.text")
            }
        }
        .toolbar { toolbar }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup {
            Button("Dodaj pliki", systemImage: "plus") { model.isImporting = true }
                .help("Dodaj pliki PDF")
            Button("Konwertuj oczekujące", systemImage: "play") { model.convertWaiting() }
                .help("Konwertuj wszystkie oczekujące pliki")
                .disabled(!model.hasWaitingItems)
        }
        ToolbarSpacer(.fixed)
        ToolbarItemGroup {
            CopyButton()
            Button { model.isExporting = true } label: {
                Label("Eksportuj", systemImage: "square.and.arrow.up").labelStyle(.titleAndIcon)
            }
            .help("Zapisz gotowe pliki Markdown")
            .disabled(model.readyItems.isEmpty)
        }
        ToolbarSpacer(.fixed)
        ToolbarItem {
            Button("Opcje konwersji", systemImage: "sidebar.trailing") { isInspectorShown.toggle() }
                .help(isInspectorShown ? "Ukryj opcje" : "Pokaż opcje")
        }
    }
}

/// Kopiuje wynik i na chwilę pokazuje potwierdzenie.
private struct CopyButton: View {
    @Environment(AppModel.self) private var model
    @State private var copies = 0
    @State private var isConfirmed = false

    var body: some View {
        Button(isConfirmed ? "Skopiowano" : "Kopiuj Markdown", systemImage: isConfirmed ? "checkmark" : "doc.on.doc") {
            model.copySelectedMarkdown()
            copies += 1
        }
        .help("Kopiuj Markdown wybranego pliku")
        .disabled(model.selectedItem?.isReady != true)
        .task(id: copies) {
            guard copies > 0 else { return }
            isConfirmed = true
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { isConfirmed = false }
        }
    }
}
