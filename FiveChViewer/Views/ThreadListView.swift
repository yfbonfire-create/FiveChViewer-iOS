import SwiftUI

struct ThreadListView: View {
    let board: Board
    @Binding var path: [Route]

    @EnvironmentObject private var store: UserDataStore

    @State private var threads: [ThreadSummary] = []
    @State private var isLoading = false
    @State private var errorMessage: String? = nil
    @State private var searchText = ""

    private var visibleThreads: [ThreadSummary] {
        if searchText.isEmpty { return threads }
        return threads.filter { $0.title.contains(searchText) }
    }

    var body: some View {
        Group {
            if isLoading && threads.isEmpty {
                ProgressView("スレッド一覧を取得中…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let errorMessage, threads.isEmpty {
                ContentUnavailableView {
                    Label("取得できませんでした", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(errorMessage)
                } actions: {
                    Button("再試行") {
                        Task { await load() }
                    }
                }
            } else {
                List(visibleThreads) { thread in
                    threadRow(thread)
                }
                .refreshable {
                    await load()
                }
            }
        }
        .navigationTitle(board.name)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $searchText, prompt: "スレッド名で検索")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    path.removeAll()
                } label: {
                    Image(systemName: "house")
                }
                .accessibilityLabel("板一覧へ戻る")
            }
        }
        .task {
            if threads.isEmpty {
                await load()
            }
        }
    }

    private func threadRow(_ thread: ThreadSummary) -> some View {
        let target = ThreadTarget(site: board.site, server: board.server, dir: board.dir,
                                  boardName: board.name, threadKey: thread.threadKey,
                                  title: thread.title)
        let unread = store.unreadCount(identity: target.identity,
                                        lastResCount: thread.resCount)
        let hasReadPosition = store.readPosition(identity: target.identity) != nil
        return NavigationLink(value: Route.thread(target)) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(thread.title)
                        .lineLimit(2)
                    Text("\(thread.resCount)レス")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if hasReadPosition && unread > 0 {
                    Text("\(unread)")
                        .font(.caption.bold())
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color.red, in: Capsule())
                        .foregroundStyle(.white)
                }
                Button {
                    store.toggleThreadFavorite(target, resCount: thread.resCount)
                } label: {
                    Image(systemName: store.isThreadFavorite(target) ? "star.fill" : "star")
                        .foregroundStyle(store.isThreadFavorite(target) ? .yellow : .secondary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(store.isThreadFavorite(target) ? "お気に入りから外す" : "お気に入りに追加")
            }
        }
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            threads = try await BBSClient.shared.fetchThreads(board: board)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
