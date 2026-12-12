import AppKit
import PDFToMarkdownCore
import SwiftUI

/// Projekt: MagicPath, „Arkusz eksportu”.
struct ExportSheet: View {
    @Environment(\.dismiss) private var dismiss
    let items: [QueueItem]
    @State private var selection: Set<QueueItem.ID>
    @State private var folder: URL?
    @State private var conflictPolicy = MarkdownExporter.ConflictPolicy.keepBoth
    @State private var isChoosingFolder = false
    @State private var exported: [URL]?
    @State private var errorMessage: String?

    init(items: [QueueItem]) {
        self.items = items
        _selection = State(initialValue: Set(items.filter(\.isReady).map(\.id)))
    }

    private var ready: [QueueItem] { items.filter(\.isReady) }
    private var chosen: [QueueItem] { ready.filter { selection.contains($0.id) } }

    var body: some View {
        Group {
            if let exported {
                summary(exported)
            } else {
                form
            }
        }
        .frame(width: 480)
        .fileImporter(isPresented: $isChoosingFolder, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { folder = url }
        }
    }

    private var form: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    ForEach(ready) { item in
                        Toggle(isOn: isSelected(item)) {
                            HStack {
                                Text("\(item.baseName).md").lineLimit(1).truncationMode(.middle)
                                if item.isEdited {
                                    Spacer()
                                    Text("z poprawkami").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .toggleStyle(.checkbox)
                    }
                } header: {
                    Text("Eksport do Markdown")
                } footer: {
                    if items.count > ready.count {
                        Text("Pominięto \(Plural.files(items.count - ready.count)) bez gotowego wyniku.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Section {
                    LabeledContent("Folder") {
                        if let folder {
                            Label(folder.lastPathComponent, systemImage: "folder").help(folder.path)
                        }
                        Button(folder == nil ? "Wybierz…" : "Zmień…") { isChoosingFolder = true }
                    }
                    Picker("Gdy plik już istnieje", selection: $conflictPolicy) {
                        Text("Zachowaj oba").tag(MarkdownExporter.ConflictPolicy.keepBoth)
                        Text("Zastąp").tag(MarkdownExporter.ConflictPolicy.replace)
                        Text("Pomiń").tag(MarkdownExporter.ConflictPolicy.skip)
                    }
                }
                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .fixedSize(horizontal: false, vertical: ready.count <= 8)

            HStack {
                Spacer()
                Button("Anuluj", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(chosen.isEmpty ? "Eksportuj" : "Eksportuj \(Plural.files(chosen.count))", action: export)
                    .keyboardShortcut(.defaultAction)
                    .disabled(chosen.isEmpty || folder == nil)
            }
            .padding([.horizontal, .bottom], 20)
        }
    }

    private func summary(_ urls: [URL]) -> some View {
        VStack(spacing: 12) {
            Image(systemName: urls.isEmpty ? "minus.circle.fill" : "checkmark.circle.fill")
                .font(.system(size: 46))
                .foregroundStyle(urls.isEmpty ? AnyShapeStyle(.secondary) : AnyShapeStyle(.green))
            Text(urls.isEmpty ? "Nie zapisano żadnego pliku" : "Zapisano \(Plural.files(urls.count))")
                .font(.title2.bold())
            if chosen.count > urls.count {
                Text("Pominięto \(Plural.files(chosen.count - urls.count)), bo takie pliki już są w folderze.")
                    .foregroundStyle(.secondary)
            }
            HStack {
                if !urls.isEmpty {
                    Button("Pokaż w Finderze") { NSWorkspace.shared.activateFileViewerSelecting(urls) }
                }
                Button("Gotowe") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 8)
        }
        .padding(28)
    }

    private func isSelected(_ item: QueueItem) -> Binding<Bool> {
        Binding {
            selection.contains(item.id)
        } set: { isOn in
            if isOn { selection.insert(item.id) } else { selection.remove(item.id) }
        }
    }

    private func export() {
        guard let folder else { return }
        let didAccess = folder.startAccessingSecurityScopedResource()
        defer { if didAccess { folder.stopAccessingSecurityScopedResource() } }
        do {
            let documents = chosen.map { MarkdownExporter.Document(name: $0.baseName, markdown: $0.markdown, images: $0.images) }
            exported = try MarkdownExporter().export(documents, to: folder, onConflict: conflictPolicy)
        } catch {
            errorMessage = "Nie udało się zapisać plików: \(error.localizedDescription)"
        }
    }
}
