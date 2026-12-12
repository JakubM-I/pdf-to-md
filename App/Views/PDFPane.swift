import PDFKit
import SwiftUI

struct PDFPane: NSViewRepresentable {
    let url: URL
    let password: String?
    /// Strona widoczna w panelu Markdown.
    let page: Int
    let followsPage: Bool
    let onPageChange: (Int) -> Void

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.displayMode = .singlePageContinuous
        view.autoScales = true
        view.backgroundColor = .underPageBackgroundColor
        let document = PDFDocument(url: url)
        if let password { document?.unlock(withPassword: password) }
        view.document = document
        NotificationCenter.default.addObserver(
            context.coordinator, selector: #selector(Coordinator.pageChanged), name: .PDFViewPageChanged, object: view
        )
        return view
    }

    func updateNSView(_ view: PDFView, context: Context) {
        context.coordinator.onPageChange = onPageChange
        guard followsPage, let document = view.document, let target = document.page(at: page),
              view.currentPage != target else { return }
        view.go(to: target)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onPageChange: onPageChange)
    }

    @MainActor
    final class Coordinator: NSObject {
        var onPageChange: (Int) -> Void

        init(onPageChange: @escaping (Int) -> Void) {
            self.onPageChange = onPageChange
        }

        @objc func pageChanged(_ notification: Notification) {
            guard let view = notification.object as? PDFView, let page = view.currentPage,
                  let index = view.document?.index(for: page) else { return }
            onPageChange(index)
        }
    }
}
