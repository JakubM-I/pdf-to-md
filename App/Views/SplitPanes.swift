import SwiftUI

/// Dwa panele z przesuwaną linią podziału, zawsze mieszczące się w dostępnej szerokości.
/// `HSplitView` wewnątrz `NavigationSplitView` z inspektorem rozpychał zawartość poza okno.
struct SplitPanes<Leading: View, Trailing: View>: View {
    private let minimumPaneWidth: CGFloat = 220
    /// Uchwyt ma własne miejsce między panelami. Nałożony na nie przegrywał z paskiem przewijania PDF.
    private let handleWidth: CGFloat = 12

    @AppStorage("splitFraction") private var fraction = 0.5
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    var body: some View {
        GeometryReader { geometry in
            let width = max(geometry.size.width - handleWidth, 1)
            HStack(spacing: 0) {
                leading.frame(width: clamped(width * fraction, in: width))
                SplitHandle()
                    .frame(width: handleWidth)
                    .gesture(
                        DragGesture(minimumDistance: 1, coordinateSpace: .named("split")).onChanged { drag in
                            fraction = clamped(drag.location.x - handleWidth / 2, in: width) / width
                        }
                    )
                    .accessibilityAdjustableAction { direction in
                        let step = direction == .increment ? 0.05 : -0.05
                        fraction = clamped(width * (fraction + step), in: width) / width
                    }
                trailing.frame(maxWidth: .infinity)
            }
            .coordinateSpace(.named("split"))
        }
    }

    private func clamped(_ value: CGFloat, in width: CGFloat) -> CGFloat {
        min(max(value, minimumPaneWidth), max(width - minimumPaneWidth, minimumPaneWidth))
    }
}

private struct SplitHandle: View {
    @State private var isHovered = false

    var body: some View {
        ZStack {
            Divider()
            Capsule()
                .fill(isHovered ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                .frame(width: 4, height: 36)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(.rect)
        .onHover { isHovered = $0 }
        .pointerStyle(.columnResize)
        .accessibilityElement()
        .accessibilityLabel("Podział paneli")
        .accessibilityIdentifier("split-handle")
    }
}
