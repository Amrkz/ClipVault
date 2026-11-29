import SwiftUI

/// The popover: search on top, history list below (newest first, pinned
/// section at the top when there is no search query).
///
/// Keyboard:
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
    @FocusState private var searchFocused: Bool
    @State private var compareFirst: ClipboardItem?
    @State private var compareSecond: ClipboardItem?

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
            if compareFirst != nil, compareSecond == nil {
                compareBanner
            }
            if store.isLocked {
                lockedState
            } else if visibleItems.isEmpty {
                emptyState
            } else {
                historyList
            }
            footer
        }
        .frame(width: 420, height: 480)
        .background(.regularMaterial)
        .onAppear {
            selectedID = visibleItems.first?.id
            searchFocused = true
        }
        .onChange(of: searchText) { _, _ in
            selectedID = visibleItems.first?.id
        }
        .sheet(isPresented: Binding(
            get: { compareFirst != nil && compareSecond != nil },
            set: { if !$0 { compareFirst = nil; compareSecond = nil } }
        )) {
            if let first = compareFirst, let second = compareSecond {
                ClipboardDiffView(first: first, second: second) {
                    compareFirst = nil
                    compareSecond = nil
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .copyDrawerCopyOnly)) { note in
            if let item = note.object as? ClipboardItem {
                copyOnlyText = item.displayPreview
                showCopyOnlyNotice = true
            }
        }
        .onKeyPress(.return, phases: .down) { press in
            guard let item = selectedItem() else { return .ignored }
            onPick(item, press.modifiers.contains(.option))
            return .handled
        }
        .onKeyPress(.escape, phases: .down) { _ in
            if !searchText.isEmpty { searchText = "" } else { onClose() }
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
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.secondary)
            TextField("Search clipboard history", text: $searchText)
                .textFieldStyle(.plain)
                .font(.system(size: 14))
                .focused($searchFocused)
                .environment(\.layoutDirection, SearchNormalizer.hasStrongRTL(searchText) ? .rightToLeft : .leftToRight)
                .multilineTextAlignment(SearchNormalizer.hasStrongRTL(searchText) ? .trailing : .leading)
            if !searchText.isEmpty {
                Button(action: { searchText = "" }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 34)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.primary.opacity(0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(Theme.accent.opacity(searchFocused ? 0.45 : 0), lineWidth: 2)
        )
        .padding(.horizontal, 12)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    private var compareBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.left.arrow.right")
            Text("Choose a second text clip to compare with “\(String((compareFirst?.displayPreview ?? "").prefix(24)))…”.")
                .font(.system(size: 12))
                .lineLimit(2)
            Spacer()
            Button("Cancel") { compareFirst = nil }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .semibold))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Theme.accent.opacity(0.14))
        )
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
    }

    private var copyOnlyBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle")
            Text("Copied “\(String(copyOnlyText.prefix(30)))…” — press ⌘V to paste. Allow Accessibility for auto-paste.")
                .font(.system(size: 12))
                .lineLimit(2)
            Spacer()
            Button("Dismiss") { showCopyOnlyNotice = false }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .semibold))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.orange.opacity(0.18))
        )
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
    }

    private var lockedState: some View {
        VStack(spacing: 10) {
            Image(systemName: "lock.fill")
                .font(.largeTitle)
                .foregroundColor(.secondary)
            Text("History is locked")
                .font(.headline)
            Text("Unlock with Touch ID or your Mac password to show clipboard history on this Mac.")
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
            Button("Unlock…") {
                Task { await store.unlock() }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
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
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    if !isSearching && !pinnedVisible.isEmpty {
                        sectionHeader("Pinned", top: 6)
                        ForEach(Array(pinnedVisible.enumerated()), id: \.element.id) { index, item in
                            row(for: item, index: index)
                        }
                    }
                    sectionHeader(isSearching ? "\(visibleItems.count) results" : "History",
                                  top: (!isSearching && !pinnedVisible.isEmpty) ? 10 : 6)
                    if isSearching {
                        ForEach(Array(visibleItems.enumerated()), id: \.element.id) { index, item in
                            row(for: item, index: index)
                        }
                    } else {
                        ForEach(Array(unpinnedVisible.enumerated()), id: \.element.id) { index, item in
                            row(for: item, index: pinnedVisible.count + index)
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 6)
            }
            .onChange(of: selectedID) { _, id in
                if let id { proxy.scrollTo(id) }
            }
        }
    }

    private func sectionHeader(_ title: String, top: CGFloat) -> some View {
        Text(title.uppercased())
            .font(.system(size: 11, weight: .semibold))
            .tracking(0.44)
            .foregroundColor(.secondary)
            .padding(.horizontal, 8)
            .padding(.top, top)
            .padding(.bottom, 4)
    }

    private func row(for item: ClipboardItem, index: Int) -> some View {
        RowView(item: item, store: store, isSelected: selectedID == item.id, index: index,
                query: isSearching ? searchText : "")
            .id(item.id)
            .onTapGesture {
                selectedID = item.id
                if let first = compareFirst, compareSecond == nil {
                    if item.id != first.id, item.type == .text || item.type == .richText {
                        compareSecond = item
                    }
                } else {
                    onPick(item, false)
                }
            }
            .contextMenu {
                Button("Paste") { onPick(item, false) }
                Button("Paste as Plain Text") { onPick(item, true) }
                Button("Copy Only") {
                    PasteboardService.shared.writeToPasteboard(item)
                }
                if SourceJump.canJump(to: item) {
                    Button(SourceJump.jumpTitle(for: item)) { _ = SourceJump.jump(to: item) }
                }
                if item.type == .text || item.type == .richText {
                    Button("Compare with…") { compareFirst = item; compareSecond = nil }
                }
                Divider()
                Button(item.pinned ? "Unpin" : "Pin") { store.togglePin(item) }
                if item.isSecret, item.expiresAt != nil {
                    Button("Keep (don't expire)") { store.keepSecret(item) }
                }
                Button("Delete", role: .destructive) { store.remove(item) }
            }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Text("\(store.items.count) items · \(store.pinnedItems.count) pinned")
            Spacer()
            hint("⏎", "paste")
            hint("⌥⏎", "plain")
            if isSearching {
                hint("esc", "clear")
            } else {
                hint("⌘P", "pin")
                hint("⌫", "delete")
            }
        }
        .font(.system(size: 11.5))
        .foregroundColor(.secondary)
        .padding(.horizontal, 14)
        .frame(height: 36)
        .background(Color.primary.opacity(0.04))
        .overlay(Divider(), alignment: .top)
    }

    private func hint(_ key: String, _ label: String) -> some View {
        HStack(spacing: 3) {
            Text(key).fontWeight(.semibold).foregroundColor(.primary)
            Text(label)
        }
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
