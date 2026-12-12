import PDFToMarkdownCore
import SwiftUI

struct MarkdownPane: View {
    @Environment(AppModel.self) private var model
    let item: QueueItem
    @Binding var visiblePage: Int
    let isActive: Bool
    @AppStorage("showsRenderedMarkdown") private var showsRendered = false
    @State private var scrolledPage: Int?

    var body: some View {
        VStack(spacing: 0) {
            if !item.pages.isEmpty && item.hasText {
                header
                if item.pendingOptions != nil { pendingBanner }
                pages
            } else {
                placeholder
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(.background)
    }

    private var header: some View {
        HStack {
            // W wąskim panelu nazwa ustępuje miejsca przełącznikowi.
            ViewThatFits(in: .horizontal) {
                Text("Markdown").font(.headline).foregroundStyle(.secondary).fixedSize()
                Color.clear.frame(width: 0, height: 0)
            }
            Spacer()
            Picker("Widok Markdown", selection: $showsRendered) {
                Text("Źródło").tag(false)
                Text("Podgląd").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private var pages: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 20) {
                ForEach(item.pages) { page in
                    VStack(alignment: .leading, spacing: 10) {
                        pageMark(page.index + 1)
                        if showsRendered {
                            RenderedMarkdown(text: item.text(of: page), images: page.images)
                        } else {
                            MarkdownSourceEditor(
                                text: Binding(
                                    get: { item.text(of: page) },
                                    set: { item.setText($0, of: page) }
                                ),
                                isEditable: item.status == .done
                            )
                            .accessibilityLabel("Markdown, strona \(page.index + 1)")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .scrollTargetLayout()
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .scrollPosition(id: $scrolledPage, anchor: .top)
        .onChange(of: scrolledPage) { _, page in
            if isActive, let page { visiblePage = page }
        }
        .onChange(of: visiblePage) { _, page in
            if !isActive, item.pages.contains(where: { $0.index == page }) { scrolledPage = page }
        }
    }

    private func pageMark(_ number: Int) -> some View {
        HStack(spacing: 10) {
            Text("Strona \(number)").font(.caption).foregroundStyle(.secondary)
            VStack { Divider() }
        }
    }

    private var pendingBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Nowe opcje wymagają ponownej konwersji. Twoje poprawki w tym pliku zostaną utracone.")
                .fixedSize(horizontal: false, vertical: true)
            ViewThatFits(in: .horizontal) {
                HStack { pendingButtons }
                VStack(alignment: .leading) { pendingButtons }
            }
            .controlSize(.small)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.yellow.opacity(0.2), in: .rect(cornerRadius: 12))
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private var pendingButtons: some View {
        Button("Zachowaj poprawki") { model.keepEdits(of: item) }
            .fixedSize()
        Button("Konwertuj ponownie") { model.acceptPendingOptions(of: item) }
            .buttonStyle(.borderedProminent)
            .fixedSize()
    }

    @ViewBuilder
    private var placeholder: some View {
        switch item.status {
        case .waiting, .locked:
            ContentUnavailableView {
                Label("Gotowy do konwersji", systemImage: "doc.text")
            } description: {
                Text("Sprawdź opcje po prawej albo od razu zacznij.")
            } actions: {
                Button("Konwertuj") { model.convert(item) }.buttonStyle(.borderedProminent)
            }
        case .queued:
            progress(title: "W kolejce", value: nil)
        case .running(let completed, let total):
            progress(title: "Konwersja", value: (completed, total))
        case .done:
            ContentUnavailableView(
                "Brak tekstu na wybranych stronach",
                systemImage: "doc.viewfinder",
                description: Text(
                    item.options.ocr == .never
                        ? "Jeśli to skan, zmień opcję OCR na Automatycznie."
                        : "Strony są puste albo nie udało się odczytać z nich tekstu."
                )
            )
        case .failed(let message):
            ContentUnavailableView {
                Label("Nie udało się przekonwertować pliku", systemImage: "exclamationmark.triangle")
            } description: {
                Text(message)
            } actions: {
                Button("Spróbuj ponownie") { model.convert(item) }
            }
        }
    }

    private func progress(title: String, value: (completed: Int, total: Int)?) -> some View {
        VStack(spacing: 10) {
            Text(title).font(.title3.weight(.semibold))
            if let value {
                ProgressView(value: Double(value.completed), total: Double(max(value.total, 1)))
                    .frame(width: 220)
                Text("Strona \(value.completed) z \(value.total)")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                if value.completed == 0 { SlowStartNote() }
            } else {
                ProgressView().controlSize(.small)
            }
            Button("Zatrzymaj") { model.stop(item) }
        }
    }
}

/// Wyjaśnia przestój, gdy system pierwszy raz wczytuje model rozpoznawania.
private struct SlowStartNote: View {
    @State private var isShown = false

    var body: some View {
        Text("Pierwsza konwersja może potrwać ponad minutę, bo system przygotowuje model rozpoznawania.")
            .font(.caption)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: 260)
            .opacity(isShown ? 1 : 0)
            .accessibilityHidden(!isShown)
            .task {
                try? await Task.sleep(for: .seconds(4))
                isShown = true
            }
    }
}

/// Prosty podgląd: nagłówki, listy, tabele, obrazy i akapity. Pozostałe elementy pokazuje jako tekst.
struct RenderedMarkdown: View {
    let text: String
    var images: [ExtractedImage] = []

    private var blocks: [String] {
        text.split(separator: /\n\s*\n/).map { $0.trimmingCharacters(in: .newlines) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                view(for: block)
            }
        }
        .textSelection(.enabled)
        .frame(maxWidth: 620, alignment: .leading)
    }

    @ViewBuilder
    private func view(for block: String) -> some View {
        if let heading = block.wholeMatch(of: /(#{1,6}) (.+)/) {
            let level = heading.1.count
            Text(inline(String(heading.2)))
                .font(level == 1 ? .title.bold() : level == 2 ? .title2.weight(.semibold) : .headline)
                .accessibilityAddTraits(.isHeader)
        } else if let image = image(in: block) {
            image
        } else if let rows = tableRows(block) ?? htmlTableRows(block) {
            table(rows)
        } else if block.hasPrefix("<") {
            Text(block).font(.callout.monospaced())
        } else {
            Text(inline(block.replacing(#/(?m)^( *)[-*] /#) { "\($0.1)•  " }))
                .lineSpacing(3)
        }
    }

    private func table(_ rows: [[String]]) -> some View {
        Grid(alignment: .topLeading, horizontalSpacing: 16, verticalSpacing: 6) {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                GridRow {
                    ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
                        let parts = split(cell)
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(parts.images, id: \.path) { PagePicture(image: $0, label: "Obraz").frame(maxWidth: 120, maxHeight: 90) }
                            if !parts.text.isEmpty || parts.images.isEmpty {
                                Text(inline(parts.text)).fontWeight(index == 0 ? .semibold : nil)
                            }
                        }
                    }
                }
                Divider()
            }
        }
    }

    /// Obrazy z komórki i tekst bez odnośników do nich.
    private func split(_ cell: String) -> (images: [ExtractedImage], text: String) {
        let found = images.filter { cell.contains("](\($0.path))") }
        let text = found.reduce(cell) { text, image in
            text.replacing(#/!\[[^\]]*\]\(([^)]+)\) ?/#) { $0.1 == image.path ? "" : String($0.0) }
        }
        return (found, text.trimmingCharacters(in: .whitespaces))
    }

    /// Obraz, jeśli fragment jest samym odnośnikiem do niego.
    private func image(in block: String) -> PagePicture? {
        guard let match = block.wholeMatch(of: /!\[([^\]]*)\]\(([^)]+)\)/),
              let image = images.first(where: { $0.path == match.2 }) else { return nil }
        return PagePicture(image: image, label: String(match.1))
    }

    /// Komórki tabeli Markdown bez wiersza oddzielającego nagłówek.
    private func tableRows(_ block: String) -> [[String]]? {
        var lines = block.components(separatedBy: "\n")
        guard lines.count > 1, lines.allSatisfy({ $0.hasPrefix("|") }), lines[1].wholeMatch(of: /[|:\- ]+/) != nil else { return nil }
        lines.remove(at: 1)
        return lines.map { line in
            line.replacing("\\|", with: "\u{0}").split(separator: "|", omittingEmptySubsequences: false)
                .dropFirst().dropLast()
                .map { $0.replacing("\u{0}", with: "|").trimmingCharacters(in: .whitespaces) }
        }
    }

    /// Tabela HTML w postaci, w jakiej zapisuje ją konwersja. Inny HTML zostaje tekstem.
    private func htmlTableRows(_ block: String) -> [[String]]? {
        guard block.hasPrefix("<table>"), block.hasSuffix("</table>") else { return nil }
        let rows = block.matches(of: /<tr>(.*?)<\/tr>/).map { row in
            row.1.matches(of: /<t[hd]>(.*?)<\/t[hd]>/).map { cell in
                String(cell.1).replacing(/<img src="([^"]+)" alt="([^"]*)">/) { "![\($0.2)](\($0.1))" }
                    .replacing("&lt;", with: "<").replacing("&gt;", with: ">").replacing("&amp;", with: "&")
            }
        }
        return rows.isEmpty ? nil : rows
    }

    private func inline(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }
}

private struct PagePicture: View {
    let image: ExtractedImage
    let label: String
    @State private var picture: NSImage?

    var body: some View {
        Group {
            if let picture {
                Image(nsImage: picture)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxWidth: min(picture.size.width, 480), maxHeight: 360, alignment: .leading)
            } else {
                Color.clear.frame(height: 40)
            }
        }
        .accessibilityElement()
        .accessibilityAddTraits(.isImage)
        .accessibilityLabel(label)
        .task(id: image) { picture = NSImage(data: image.data) }
    }
}
