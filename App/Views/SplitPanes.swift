import AppKit
import SwiftUI

/// Dwa panele z przesuwaną linią podziału, zawsze mieszczące się w dostępnej szerokości.
/// `HSplitView` wewnątrz `NavigationSplitView` z inspektorem rozpychał zawartość poza okno.
struct SplitPanes<Leading: View, Trailing: View>: View {
    private let minimumPaneWidth: CGFloat = 220
    private let handleWidth: CGFloat = 12

    @AppStorage("splitFraction") private var fraction = 0.5
    @State private var widthAtDragStart: CGFloat = 0
    @State private var isHovered = false
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    var body: some View {
        GeometryReader { geometry in
            let width = max(geometry.size.width - handleWidth, 1)
            let leadingWidth = clamped(width * fraction, in: width)
            HStack(spacing: 0) {
                leading.frame(width: leadingWidth)
                ZStack {
                    Divider()
                    Capsule()
                        .fill(isHovered ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                        .frame(width: 4, height: 36)
                    SplitHandle(
                        onDragStart: { widthAtDragStart = leadingWidth },
                        onDrag: { fraction = clamped(widthAtDragStart + $0, in: width) / width },
                        onStep: { fraction = clamped(leadingWidth + $0, in: width) / width }
                    )
                }
                .frame(width: handleWidth)
                .onHover { isHovered = $0 }
                trailing.frame(maxWidth: .infinity)
            }
        }
    }

    private func clamped(_ value: CGFloat, in width: CGFloat) -> CGFloat {
        min(max(value, minimumPaneWidth), max(width - minimumPaneWidth, minimumPaneWidth))
    }
}

/// Uchwyt obsługuje mysz przez AppKit, bo na macOS 27 `DragGesture` w tym miejscu nie dostaje zdarzeń.
private struct SplitHandle: NSViewRepresentable {
    let onDragStart: () -> Void
    /// Przesunięcie w poziomie od początku przeciągania.
    let onDrag: (CGFloat) -> Void
    /// Krok z VoiceOver.
    let onStep: (CGFloat) -> Void

    func makeNSView(context: Context) -> HandleView {
        let view = HandleView()
        view.setAccessibilityElement(true)
        view.setAccessibilityRole(.splitter)
        view.setAccessibilityLabel("Podział paneli")
        view.setAccessibilityIdentifier("split-handle")
        return view
    }

    func updateNSView(_ view: HandleView, context: Context) {
        view.handle = self
    }

    final class HandleView: NSView {
        var handle: SplitHandle?
        private var startX: CGFloat = 0

        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func resetCursorRects() {
            addCursorRect(bounds, cursor: .columnResize)
        }

        override func mouseDown(with event: NSEvent) {
            startX = event.locationInWindow.x
            handle?.onDragStart()
        }

        override func mouseDragged(with event: NSEvent) {
            handle?.onDrag(event.locationInWindow.x - startX)
        }

        override func accessibilityPerformIncrement() -> Bool {
            handle?.onStep(40)
            return true
        }

        override func accessibilityPerformDecrement() -> Bool {
            handle?.onStep(-40)
            return true
        }
    }
}
