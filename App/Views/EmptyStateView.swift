import SwiftUI

/// Strefa upuszczania na całe okno. Projekt: MagicPath, „Okno główne – stan pusty”.
struct EmptyStateView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isDropTargeted: Bool

    var body: some View {
        VStack(spacing: 0) {
            sheets
                .padding(.bottom, 36)
            Text(isDropTargeted ? "Upuść, aby dodać do kolejki" : "Przeciągnij tu pliki PDF")
                .font(.largeTitle.bold())
            Text("Możesz dodać kilka naraz. Konwersja odbywa się na tym Macu, bez wysyłania plików.")
                .font(.title3)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 400)
                .padding(.top, 8)
            Button("Wybierz pliki…") { model.isImporting = true }
                .buttonStyle(.borderedProminent)
                .controlSize(.extraLarge)
                .padding(.top, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 18)
                .fill(isDropTargeted ? AnyShapeStyle(.tint.opacity(0.1)) : AnyShapeStyle(.quinary))
                .strokeBorder(isDropTargeted ? AnyShapeStyle(.tint) : AnyShapeStyle(.separator), lineWidth: isDropTargeted ? 3 : 1)
        }
        .padding(12)
        .animation(reduceMotion ? nil : .snappy, value: isDropTargeted)
    }

    private var sheets: some View {
        ZStack {
            sheet(.white) {
                bar(Color(white: 0.25), width: 74, height: 10)
                ForEach(0..<3, id: \.self) { _ in bar(Color(white: 0.82), width: 100, height: 5) }
                bar(Color(red: 0.87, green: 0.91, blue: 0.93), width: 100, height: 38)
                bar(Color(white: 0.82), width: 100, height: 5)
                bar(Color(white: 0.82), width: 60, height: 5)
            }
            .rotationEffect(.degrees(isDropTargeted ? -9 : -5))
            .offset(x: isDropTargeted ? -66 : -48, y: -8)

            sheet(Color(red: 0.12, green: 0.14, blue: 0.16)) {
                Text("## Wyniki").bold().foregroundStyle(Color(red: 0.49, green: 0.72, blue: 1))
                Text("- Pomost")
                Text("- Ujście")
                Text("| pH | 7,8 |")
            }
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(Color(white: 0.92))
            .rotationEffect(.degrees(isDropTargeted ? 8 : 4))
            .offset(x: isDropTargeted ? 66 : 48, y: 8)
        }
        .frame(height: 190)
        .accessibilityHidden(true)
    }

    private func sheet(_ color: Color, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8, content: content)
            .padding(14)
            .frame(width: 128, height: 168, alignment: .topLeading)
            .background(color, in: .rect(cornerRadius: 5))
            .shadow(color: .black.opacity(0.16), radius: 14, y: 8)
    }

    private func bar(_ color: Color, width: CGFloat, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 2).fill(color).frame(width: width, height: height)
    }
}
