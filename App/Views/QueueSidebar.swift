import SwiftUI

struct QueueSidebar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        List(selection: $model.selectedID) {
            Section("Kolejka") {
                ForEach(model.items) { item in
                    QueueRow(item: item)
                        .contextMenu {
                            Button("Usuń z kolejki", role: .destructive) { model.remove(item) }
                        }
                }
            }
        }
        .onDeleteCommand {
            if let item = model.selectedItem { model.remove(item) }
        }
        .safeAreaInset(edge: .bottom) {
            Text("Gotowe \(model.readyItems.count) z \(model.items.count)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
        }
    }
}

private struct QueueRow: View {
    let item: QueueItem

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(item.name)
                    .fontWeight(.medium)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(item.statusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Spacer(minLength: 8)
            statusIcon
                .frame(width: 16)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 3)
        .help(item.name)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var statusIcon: some View {
        switch item.status {
        case .waiting, .queued: Image(systemName: "clock").foregroundStyle(.secondary)
        case .running(let completed, let total):
            ProgressView(value: Double(completed), total: Double(max(total, 1)))
                .progressViewStyle(.circular)
                .controlSize(.small)
        case .done where !item.hasText: Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
        case .done: Image(systemName: "checkmark").foregroundStyle(.green)
        case .locked: Image(systemName: "lock").foregroundStyle(.orange)
        case .failed: Image(systemName: "exclamationmark.circle").foregroundStyle(.red)
        }
    }
}
