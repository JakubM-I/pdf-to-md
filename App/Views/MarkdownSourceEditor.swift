import AppKit
import SwiftUI

/// Edytor źródła jednej strony. Rośnie razem z tekstem, a przewija go nadrzędny `ScrollView`.
struct MarkdownSourceEditor: NSViewRepresentable {
    @Binding var text: String
    let isEditable: Bool

    func makeNSView(context: Context) -> SourceTextView {
        let view = SourceTextView(usingTextLayoutManager: false)
        view.delegate = context.coordinator
        view.drawsBackground = false
        view.isRichText = false
        view.allowsUndo = true
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = true
        view.isVerticallyResizable = false
        // Źródło ma zostać dokładnie takie, jak wpisano.
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.isAutomaticSpellingCorrectionEnabled = false
        view.setSource(text)
        return view
    }

    func updateNSView(_ view: SourceTextView, context: Context) {
        context.coordinator.text = $text
        view.isEditable = isEditable
        if view.string != text {
            view.setSource(text)
            context.coordinator.undoManager.removeAllActions()
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: SourceTextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        return CGSize(width: width, height: nsView.height(forWidth: width))
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var text: Binding<String>
        let undoManager = UndoManager()

        init(text: Binding<String>) {
            self.text = text
        }

        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? SourceTextView else { return }
            view.highlight()
            view.invalidateIntrinsicContentSize()
            text.wrappedValue = view.string
        }

        func undoManager(for view: NSTextView) -> UndoManager? {
            undoManager
        }
    }
}

final class SourceTextView: NSTextView {
    private static let baseAttributes: [NSAttributedString.Key: Any] = {
        let style = NSMutableParagraphStyle()
        style.lineHeightMultiple = 1.25
        return [
            .font: NSFont.monospacedSystemFont(ofSize: 12.5, weight: .regular),
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: style,
        ]
    }()

    /// Upuszczone pliki obsługuje okno. Edytor wstawiłby ich ścieżki do tekstu.
    override func updateDragTypeRegistration() {
        unregisterDraggedTypes()
    }

    func setSource(_ source: String) {
        string = source
        highlight()
        invalidateIntrinsicContentSize()
    }

    func height(forWidth width: CGFloat) -> CGFloat {
        guard let textContainer, let layoutManager else { return 0 }
        textContainer.size = CGSize(width: width, height: .greatestFiniteMagnitude)
        layoutManager.ensureLayout(for: textContainer)
        return ceil(layoutManager.usedRect(for: textContainer).height)
    }

    func highlight() {
        guard let textStorage else { return }
        typingAttributes = Self.baseAttributes
        let source = string as NSString
        textStorage.beginEditing()
        textStorage.setAttributes(Self.baseAttributes, range: NSRange(location: 0, length: source.length))
        source.enumerateSubstrings(in: NSRange(location: 0, length: source.length), options: .byLines) { line, range, _, _ in
            guard let line else { return }
            if line.starts(with: #/\#{1,6} /#) {
                textStorage.addAttributes([
                    .font: NSFont.monospacedSystemFont(ofSize: 12.5, weight: .bold),
                    .foregroundColor: NSColor.controlAccentColor,
                ], range: range)
            } else if line.starts(with: /!\[/) {
                textStorage.addAttribute(.foregroundColor, value: NSColor.systemPurple, range: range)
            } else if line.starts(with: #/[-*] /#) {
                textStorage.addAttribute(.foregroundColor, value: NSColor.secondaryLabelColor, range: NSRange(location: range.location, length: 1))
            }
        }
        textStorage.endEditing()
    }
}
