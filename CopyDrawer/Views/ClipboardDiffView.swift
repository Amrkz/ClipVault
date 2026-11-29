import SwiftUI

struct ClipboardDiffView: View {
    let first: ClipboardItem
    let second: ClipboardItem
    var onClose: () -> Void

    private var rows: [DiffLine] {
        ClipboardDiff.preferred(of: first.text, against: second.text)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Compare")
                    .font(.headline)
                Spacer()
                Button("Done", action: onClose)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            HStack(spacing: 12) {
                label("A", first)
                label("B", second)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                        Text(row.text.isEmpty ? " " : row.text)
                            .font(.system(size: 12.5, design: .monospaced))
                            .foregroundColor(color(for: row.polarity))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 2)
                            .background(background(for: row.polarity))
                    }
                }
            }
            .frame(minHeight: 240)
            HStack(spacing: 10) {
                swatch(Color.red.opacity(0.75), "removed from A")
                swatch(Color.green.opacity(0.85), "added in B")
                Spacer()
            }
            .font(.system(size: 11))
            .foregroundColor(.secondary)
            .padding(10)
        }
        .frame(width: 520, height: 420)
    }

    private func label(_ tag: String, _ item: ClipboardItem) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(tag)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.secondary)
            Text(item.displayPreview)
                .font(.system(size: 12))
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func color(for polarity: DiffPolarity) -> Color {
        switch polarity {
        case .same: return .primary
        case .added: return Color(red: 0.05, green: 0.35, blue: 0.12)
        case .removed: return Color(red: 0.55, green: 0.1, blue: 0.1)
        }
    }

    private func background(for polarity: DiffPolarity) -> Color {
        switch polarity {
        case .same: return .clear
        case .added: return Color.green.opacity(0.16)
        case .removed: return Color.red.opacity(0.14)
        }
    }

    private func swatch(_ color: Color, _ title: String) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2)
                .fill(color)
                .frame(width: 10, height: 10)
            Text(title)
        }
    }
}
