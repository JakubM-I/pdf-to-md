import SwiftUI

/// Dwa panele z przesuwaną linią podziału, zawsze mieszczące się w dostępnej szerokości.
/// `HSplitView` wewnątrz `NavigationSplitView` z inspektorem rozpychał zawartość poza okno.
struct SplitPanes<Leading: View, Trailing: View>: View {
    private let minimumPaneWidth: CGFloat = 220

    @AppStorage("splitFraction") private var fraction = 0.5
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let leadingWidth = clamped(width * fraction, in: width)
            HStack(spacing: 0) {
                leading.frame(width: leadingWidth)
                Divider()
                trailing.frame(maxWidth: .infinity)
            }
            .overlay(alignment: .leading) {
                Color.clear
                    .frame(width: 9)
                    .contentShape(.rect)
                    .pointerStyle(.columnResize)
                    .gesture(
                        DragGesture(coordinateSpace: .named("split")).onChanged { drag in
                            fraction = clamped(drag.location.x, in: width) / width
                        }
                    )
                    .offset(x: leadingWidth - 4)
                    .accessibilityHidden(true)
            }
            .coordinateSpace(.named("split"))
        }
    }

    private func clamped(_ value: CGFloat, in width: CGFloat) -> CGFloat {
        min(max(value, minimumPaneWidth), max(width - minimumPaneWidth, minimumPaneWidth))
    }
}
