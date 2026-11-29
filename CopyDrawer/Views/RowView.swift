import AppKit
import SwiftUI

enum Theme {
    /// Brand accent from the Copy Drawer design (#0A64D8).
    static let accent = Color(red: 10/255, green: 100/255, blue: 216/255)
}

/// One history row: type icon, two-line preview, metadata, pin marker and
/// a ⌘1…9 quick-pick badge. The selected row is a solid accent fill.
struct RowView: View {
    let item: ClipboardItem
    let store: HistoryStore
    let isSelected: Bool
    let index: Int
    var query: String = ""

    private var primary: Color { isSelected ? .white : .primary }
    private var secondary: Color { isSelected ? .white.opacity(0.85) : .secondary }
    private var isRTL: Bool { SearchNormalizer.hasStrongRTL(item.previewText) }
    private var previewAlignment: HorizontalAlignment { isRTL ? .trailing : .leading }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: item.type.systemImage)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(isSelected ? .white : Theme.accent)
                .frame(width: 18, height: 18)
                .padding(.top, 1)

            VStack(alignment: previewAlignment, spacing: 2) {
                if item.type == .image, let image = store.image(for: item) {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 72)
                        .cornerRadius(7)
                        .padding(.bottom, 2)
                }
                Text(highlighted(item.displayPreview))
                    .font(.system(size: 13.5))
                    .foregroundColor(primary)
                    .lineLimit(2)
                    .truncationMode(.tail)
                    .multilineTextAlignment(isRTL ? .trailing : .leading)
                    .frame(maxWidth: .infinity, alignment: isRTL ? .trailing : .leading)
                    .environment(\.layoutDirection, isRTL ? .rightToLeft : .leftToRight)
                Text(metadata)
                    .font(.system(size: 11.5))
                    .foregroundColor(secondary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: isRTL ? .trailing : .leading)
            }
            .environment(\.layoutDirection, isRTL ? .rightToLeft : .leftToRight)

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
                .fill(isSelected ? Theme.accent : Color.clear)
        )
        .contentShape(Rectangle())
    }

    private func highlighted(_ text: String) -> AttributedString {
        var attr = AttributedString(text)
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty,
              let range = attr.range(of: q, options: .caseInsensitive) else { return attr }
        attr[range].backgroundColor = isSelected
            ? Color.white.opacity(0.28)
            : Color(red: 1, green: 0.878, blue: 0.541)
        if !isSelected { attr[range].foregroundColor = Color.black }
        return attr
    }

    private var metadata: String {
        var parts: [String] = []
        if item.isSecret {
            parts.append("Secret")
            if let end = item.expiresAt, !item.pinned {
                let remaining = end.timeIntervalSinceNow
                if remaining <= 0 {
                    parts.append("expiring")
                } else if remaining < 60 {
                    parts.append("expires in \(Int(remaining.rounded(.up)))s")
                } else if remaining < 3600 {
                    parts.append("expires in \(Int((remaining / 60).rounded(.up)))m")
                } else {
                    parts.append("expires in \(Int((remaining / 3600).rounded(.up)))h")
                }
            }
        } else {
            parts.append(item.type.displayName)
        }
        if let app = item.sourceAppName, !app.isEmpty { parts.append(app) }
        parts.append(item.shortDate)
        return parts.joined(separator: " · ")
    }
}
