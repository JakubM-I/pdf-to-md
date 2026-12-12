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

            Section {
                Picker("OCR", selection: option(\.ocr)) {
                    Text("Automatycznie").tag(ConversionOptions.OCRMode.automatic)
                    Text("Zawsze").tag(ConversionOptions.OCRMode.always)
                    Text("Nigdy").tag(ConversionOptions.OCRMode.never)
                }
            } header: {
                Text("Skany")
            } footer: {
                Text("Automatycznie: tylko strony bez tekstu. Wybierz Zawsze, gdy tekst w pliku jest uszkodzony.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker("Tabele", selection: option(\.tables)) {
                    Text("Markdown").tag(ConversionOptions.TableFormat.markdown)
                    Text("HTML").tag(ConversionOptions.TableFormat.html)
                }
                Picker("Obrazy", selection: option(\.images)) {
                    Text("Zapisz w _assets").tag(ConversionOptions.ImageMode.save)
                    Text("Pomiń").tag(ConversionOptions.ImageMode.skip)
                }
            } header: {
                Text("Tabele i obrazy")
            } footer: {
                Text("Obrazy zapisują się przy eksporcie, w folderze _assets obok pliku.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onChange(of: item.usesPageRange) { model.applyPageRange(of: item) }
        .task(id: item.pageRangeText) {
            // Czekamy, aż użytkownik skończy pisać, zamiast konwertować po każdym znaku.
            try? await Task.sleep(for: .milliseconds(500))
            if !Task.isCancelled { model.applyPageRange(of: item) }
        }
    }

    private func option<Value>(_ keyPath: WritableKeyPath<ConversionOptions, Value>) -> Binding<Value> {
        Binding {
            item.shownOptions[keyPath: keyPath]
        } set: { value in
            var options = item.shownOptions
            options[keyPath: keyPath] = value
            model.setOptions(options, for: item)
        }
    }
}
