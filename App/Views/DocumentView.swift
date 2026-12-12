import PDFToMarkdownCore
import SwiftUI

/// Oryginał i wynik obok siebie. Przewijanie jednego panelu przesuwa drugi do tej samej strony.
struct DocumentView: View {
    enum Pane { case pdf, markdown }

    let item: QueueItem
    @State private var visiblePage = 0
    /// Panel, który ostatnio był pod kursorem. Tylko on steruje przewijaniem.
    @State private var activePane = Pane.pdf

    var body: some View {
        if case .locked(let wrongPassword) = item.status {
            UnlockView(item: item, wrongPassword: wrongPassword)
        } else {
            HSplitView {
                PDFPane(
                    url: item.url,
                    password: item.password,
                    page: visiblePage,
                    followsPage: activePane == .markdown
                ) { page in
                    if activePane == .pdf { visiblePage = page }
                }
                .onHover { if $0 { activePane = .pdf } }
                .accessibilityLabel("Oryginał PDF")
                .frame(minWidth: 240, maxWidth: .infinity, maxHeight: .infinity)

                MarkdownPane(item: item, visiblePage: $visiblePage, isActive: activePane == .markdown)
                    .onHover { if $0 { activePane = .markdown } }
                    .frame(minWidth: 280, maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

private struct UnlockView: View {
    @Environment(AppModel.self) private var model
    let item: QueueItem
    let wrongPassword: Bool
    @State private var password = ""

    var body: some View {
        ContentUnavailableView {
            Label("Ten plik jest chroniony hasłem", systemImage: "lock")
        } description: {
            Text(wrongPassword ? "To hasło nie pasuje. Spróbuj ponownie." : "Podaj hasło do dokumentu, aby go przekonwertować.")
        } actions: {
            HStack {
                SecureField("Hasło", text: $password)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 180)
                    .onSubmit(unlock)
                Button("Odblokuj", action: unlock)
                    .buttonStyle(.borderedProminent)
                    .disabled(password.isEmpty)
            }
        }
    }

    private func unlock() {
        guard !password.isEmpty else { return }
        model.unlock(item, password: password)
        password = ""
    }
}
