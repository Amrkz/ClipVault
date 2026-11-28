import AppKit
import SwiftUI

/// One history row: type icon, two-line preview, time, pin marker.
struct RowView: View {
    let item: ClipboardItem
    let store: HistoryStore
    let isSelected: Bool
    let index: Int

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: item.type.systemImage)
                .foregroundColor(.accentColor)
                .frame(width: 20, height: 20)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 3) {
                if item.type == .image, let image = store.image(for: item) {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 72)
                        .cornerRadius(6)
                }
                Text(item.previewText)
                    .font(.system(size: 13))
                    .lineLimit(2)
                    .truncationMode(.tail)
                HStack(spacing: 6) {
                    Text(item.type.displayName)
                        .font(.caption)
                        .foregroundColor(.secondary)
                    if let app = item.sourceAppName, !app.isEmpty {
                        Text("· \(app)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    Spacer()
                    Text(item.shortDate)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            if item.pinned {
                Image(systemName: "pin.fill")
                    .foregroundColor(.orange)
                    .font(.caption)
                    .padding(.top, 2)
            }
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 6)
        .background(isSelected ? Color.accentColor.opacity(0.15) : Color.clear)
        .cornerRadius(6)
        .contentShape(Rectangle())
    }
}
