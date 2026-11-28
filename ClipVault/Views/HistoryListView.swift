import SwiftUI

/// The popover: search on top, history list below (newest first, pinned
/// section at the top when there is no search query).
///
/// Keyboard (Maccy parity):
/// - Up / Down: move selection
/// - Enter: copy + auto-paste (Cmd+V, needs Accessibility)
/// - Option + Enter: paste as plain text
/// - Cmd + 1…9: quick-pick the first nine visible items
/// - Cmd + P: pin / unpin the selected item
/// - Delete: remove the selected item
/// - Cmd + Delete: clear all unpinned history
struct HistoryListView: View {

    @ObservedObject var store: HistoryStore
    var onPick: (ClipboardItem, Bool) -> Void
    var onClose: () -> Void

    @State private var searchText = ""
    @State private var selectedID: UUID?
    @State private var showCopyOnlyNotice = false
    @State private var copyOnlyText = ""

    private var visibleItems: [ClipboardItem] {
        store.filtered(query: searchText)
    }

    private var pinnedVisible: [ClipboardItem] {
        visibleItems.filter { $0.pinned }
    }

    private var unpinnedVisible: [ClipboardItem] {
        visibleItems.filter { !$0.pinned }
    }

    private var isSearching: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            if showCopyOnlyNotice {
                copyOnlyBanner
            }
            if visibleItems.isEmpty {
                emptyState
            } else {
                historyList
            }
            footer
        }
        .frame(width: 420, height: 480)
        .onAppear {
            selectedID = visibleItems.first?.id
        }
        .onChange(of: searchText) { _, _ in
            selectedID = visibleItems.first?.id
        }
        .onReceive(NotificationCenter.default.publisher(for: .clipVaultCopyOnly)) { note in
            if let item = note.object as? ClipboardItem {
                copyOnlyText = item.previewText
                showCopyOnlyNotice = true
            }
        }
        .onKeyPress(.return, phases: .down) { press in
            guard let item = selectedItem() else { return .ignored }
            onPick(item, press.modifiers.contains(.option))
            return .handled
        }
        .onKeyPress(.upArrow) {
            moveSelection(by: -1)
            return .handled
        }
        .onKeyPress(.downArrow) {
            moveSelection(by: 1)
            return .handled
        }
        .onKeyPress(.delete, phases: .down) { press in
            if press.modifiers.contains(.command) {
                store.clearUnpinned()
            } else if let item = selectedItem() {
                store.remove(item)
                selectedID = visibleItems.first?.id
            }
            return .handled
        }
        .onKeyPress("p", phases: .down) { press in
            guard press.modifiers.contains(.command), let item = selectedItem() else { return .ignored }
            store.togglePin(item)
            return .handled
        }
        .onKeyPress { press in
            // Cmd+1…9 quick-pick.
            guard press.modifiers.contains(.command),
                  let digit = Int(String(press.key.character)),
                  (1...9).contains(digit),
                  digit <= visibleItems.count else { return .ignored }
            onPick(visibleItems[digit - 1], false)
            return .handled
        }
    }

    // MARK: - Subviews

    private var searchBar: some View {
        HStack {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.secondary)
            TextField("Search clipboard history…", text: $searchText)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
            if !searchText.isEmpty {
                Button(action: { searchText = "" }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(8)
        .background(Color(nsColor: .controlBackgroundColor))
    }

    private var copyOnlyBanner: some View {
        HStack {
            Image(systemName: "info.circle")
            Text("Copied “\(String(copyOnlyText.prefix(40)))” — press Cmd+V to paste. Grant Accessibility in System Settings for auto-paste.")
                .font(.caption)
                .lineLimit(2)
            Spacer()
            Button("Dismiss") { showCopyOnlyNotice = false }
                .buttonStyle(.plain)
                .font(.caption)
        }
        .padding(8)
        .background(Color.orange.opacity(0.15))
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "doc.on.clipboard")
                .font(.largeTitle)
                .foregroundColor(.secondary)
            Text(isSearching ? "No matching items" : "Nothing copied yet")
                .font(.headline)
            Text(isSearching
                 ? "Try a different search."
                 : "Copy some text or an image and it will appear here.")
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    private var historyList: some View {
        List {
            if !isSearching && !pinnedVisible.isEmpty {
                Section("Pinned") {
                    ForEach(Array(pinnedVisible.enumerated()), id: \.element.id) { index, item in
                        row(for: item, index: index)
                    }
                }
            }
            Section(isSearching ? "Results" : "History") {
                ForEach(Array(unpinnedVisible.enumerated()), id: \.element.id) { index, item in
                    row(for: item, index: pinnedVisible.count + index)
                }
            }
        }
        .listStyle(.plain)
    }

    private func row(for item: ClipboardItem, index: Int) -> some View {
        RowView(item: item, store: store, isSelected: selectedID == item.id, index: index)
            .onTapGesture {
                selectedID = item.id
                onPick(item, false)
            }
            .contextMenu {
                Button("Paste") { onPick(item, false) }
                Button("Paste as Plain Text") { onPick(item, true) }
                Button("Copy Only") {
                    PasteboardService.shared.writeToPasteboard(item)
                }
                Divider()
                Button(item.pinned ? "Unpin" : "Pin") { store.togglePin(item) }
                Button("Delete", role: .destructive) { store.remove(item) }
            }
    }

    private var footer: some View {
        HStack {
            Text("\(store.items.count) items · \(store.pinnedItems.count) pinned")
                .font(.caption)
                .foregroundColor(.secondary)
            Spacer()
            Text("⏎ paste · ⌥⏎ plain · ⌘P pin · ⌫ delete")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color(nsColor: .controlBackgroundColor))
    }

    // MARK: - Selection

    private func selectedItem() -> ClipboardItem? {
        guard let id = selectedID else { return visibleItems.first }
        return visibleItems.first { $0.id == id } ?? visibleItems.first
    }

    private func moveSelection(by delta: Int) {
        guard !visibleItems.isEmpty else { return }
        let current = visibleItems.firstIndex { $0.id == selectedID } ?? 0
        let next = min(max(0, current + delta), visibleItems.count - 1)
        selectedID = visibleItems[next].id
    }
}
