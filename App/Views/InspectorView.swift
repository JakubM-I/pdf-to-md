import PDFToMarkdownCore
import SwiftUI

struct InspectorView: View {
    @Environment(AppModel.self) private var model
    @Bindable var item: QueueItem

    var body: some View {
        if case .locked = item.status {
            ContentUnavailableView("Opcje będą dostępne po odblokowaniu pliku", systemImage: "lock")
        } else {
            form
        }
    }

    private var form: some View {
        Form {
            Section("Strony") {
                Picker("Strony", selection: $item.usesPageRange) {
                    Text("Wszystkie").tag(false)
                    Text("Zakres").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                if item.usesPageRange {
                    TextField("Zakres", text: $item.pageRangeText, prompt: Text("1-\(item.pageCount)"))
                    if item.isPageRangeInvalid {
                        Text("Wpisz strony od 1 do \(item.pageCount), oddzielone przecinkami. Zakres zapisz z łącznikiem, np. 1-\(item.pageCount).")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
            }

            Section("Porządkowanie tekstu") {
                Toggle("Usuń nagłówki i stopki stron", isOn: option(\.removeHeadersAndFooters))
                Toggle("Łącz przeniesione wyrazy", isOn: option(\.joinHyphenatedWords))
                Toggle("Scalaj linie w akapity", isOn: option(\.unwrapHardLineBreaks))
            }

            // Silnik nie rozpoznaje jeszcze układu strony, więc te opcje tylko pokazują docelowy układ.
            Section {
                LabeledContent("Tabele", value: "Markdown")
                LabeledContent("Obrazy", value: "Zapis w _assets")
                LabeledContent("OCR", value: "Automatycznie")
            } header: {
                Text("Tabele, obrazy i skany")
            } footer: {
                Text("Jeszcze niedostępne. Na razie konwertowany jest sam tekst.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .disabled(true)
        }
        .formStyle(.grouped)
        .onChange(of: item.usesPageRange) { model.applyPageRange(of: item) }
        .task(id: item.pageRangeText) {
            // Czekamy, aż użytkownik skończy pisać, zamiast konwertować po każdym znaku.
            try? await Task.sleep(for: .milliseconds(500))
            if !Task.isCancelled { model.applyPageRange(of: item) }
        }
    }

    private func option(_ keyPath: WritableKeyPath<ConversionOptions, Bool>) -> Binding<Bool> {
        Binding {
            item.shownOptions[keyPath: keyPath]
        } set: { value in
            var options = item.shownOptions
            options[keyPath: keyPath] = value
            model.setOptions(options, for: item)
        }
    }
}
