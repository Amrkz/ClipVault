import AppKit
import SwiftUI

/// One history row: type icon, two-line preview, metadata, pin marker and
/// a ⌘1…9 quick-pick badge. The selected row is a solid accent fill.
struct RowView: View {
    let item: ClipboardItem
    let store: HistoryStore
    let isSelected: Bool
    let index: Int

    private var primary: Color { isSelected ? .white : .primary }
    private var secondary: Color { isSelected ? .white.opacity(0.85) : .secondary }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: item.type.systemImage)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(isSelected ? .white : .accentColor)
                .frame(width: 18, height: 18)
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 2) {
                if item.type == .image, let image = store.image(for: item) {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 72)
                        .cornerRadius(7)
                        .padding(.bottom, 2)
                }
                Text(item.previewText)
                    .font(.system(size: 13.5))
                    .foregroundColor(primary)
                    .lineLimit(2)
                    .truncationMode(.tail)
                Text(metadata)
                    .font(.system(size: 11.5))
                    .foregroundColor(secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if item.pinned {
                Image(systemName: "pin.fill")
                    .font(.system(size: 11))
                    .foregroundColor(isSelected ? .white : .orange)
                    .padding(.top, 3)
                    .accessibilityLabel("Pinned")
            }
            if index < 9 {
                Text("⌘\(index + 1)")
                    .font(.system(size: 11))
                    .foregroundColor(secondary)
                    .padding(.top, 2)
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 10)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(isSelected ? Color.accentColor : Color.clear)
        )
        .contentShape(Rectangle())
    }

    private var metadata: String {
        var parts = [item.type.displayName]
        if let app = item.sourceAppName, !app.isEmpty { parts.append(app) }
        parts.append(item.shortDate)
        return parts.joined(separator: " · ")
    }
}
