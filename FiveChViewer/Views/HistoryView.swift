import SwiftUI

struct HistoryView: View {
    @EnvironmentObject private var store: UserDataStore
    @State private var showingClearConfirmation = false

    var body: some View {
        Group {
            if store.history.isEmpty {
                ContentUnavailableView {
                    Label("履歴がありません", systemImage: "clock")
                } description: {
                    Text("開いたスレッドがここに記録されます。")
                }
            } else {
                List {
                    ForEach(store.history) { entry in
                        historyRow(entry)
                    }
                    .onDelete { offsets in
                        let entries = offsets.map { store.history[$0] }
                        for entry in entries {
                            store.removeHistory(entry)
                        }
                    }
                }
            }
        }
        .navigationTitle("履歴")
        .toolbar {
            if !store.history.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("すべて削除", role: .destructive) {
                        showingClearConfirmation = true
                    }
                }
            }
        }
        .confirmationDialog("履歴をすべて削除しますか？",
                            isPresented: $showingClearConfirmation,
                            titleVisibility: .visible) {
            Button("削除", role: .destructive) {
                store.clearHistory()
            }
            Button("キャンセル", role: .cancel) {}
        }
    }

    private func historyRow(_ entry: HistoryEntry) -> some View {
        let unread = store.unreadCount(identity: entry.identity,
                                        lastResCount: entry.lastResCount)
        return NavigationLink(value: Route.thread(entry.target)) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.title)
                        .lineLimit(2)
                    Text("\(entry.boardName) ・ \(entry.lastResCount)レス")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if unread > 0 {
                    Text("\(unread)")
                        .font(.caption.bold())
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color.red, in: Capsule())
                        .foregroundStyle(.white)
                }
                Button {
                    store.toggleThreadFavorite(entry.target, resCount: entry.lastResCount)
                } label: {
                    Image(systemName: store.isThreadFavorite(entry.target) ? "star.fill" : "star")
                        .foregroundStyle(store.isThreadFavorite(entry.target) ? .yellow : .secondary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(store.isThreadFavorite(entry.target) ? "お気に入りから外す" : "お気に入りに追加")
            }
        }
    }
}
