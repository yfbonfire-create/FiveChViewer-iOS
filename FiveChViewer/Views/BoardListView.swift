import SwiftUI

struct BoardListView: View {
    @EnvironmentObject private var store: UserDataStore

    @State private var categories: [BoardCategory] = []
    @State private var isLoading = false
    @State private var errorMessage: String? = nil
    @State private var searchText = ""
    @State private var showingAddBoard = false

    var body: some View {
        List {
            if !searchText.isEmpty {
                searchResultsSection
            } else {
                if !store.favorites.isEmpty {
                    Section("お気に入り板") {
                        ForEach(store.favorites) { board in
                            boardRow(board)
                        }
                        .onMove { source, destination in
                            store.moveFavoriteBoards(from: source, to: destination)
                        }
                    }
                }

                if !store.threadFavorites.isEmpty {
                    Section("お気に入りスレッド") {
                        ForEach(store.threadFavorites) { favorite in
                            threadFavoriteRow(favorite)
                        }
                    }
                }

                Section("pink 殿堂入り") {
                    ForEach(BBSClient.pinkHallOfFame) { board in
                        boardRow(board)
                    }
                }

                if isLoading && categories.isEmpty {
                    Section("5ch") {
                        HStack {
                            ProgressView()
                            Text("板一覧を取得中…")
                                .foregroundStyle(.secondary)
                        }
                    }
                } else if let errorMessage, categories.isEmpty {
                    Section("5ch") {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(errorMessage)
                                .foregroundStyle(.red)
                            Button("再試行") {
                                Task { await loadMenu() }
                            }
                        }
                    }
                } else {
                    ForEach(categories) { category in
                        Section {
                            DisclosureGroup(category.name) {
                                ForEach(category.boards) { board in
                                    boardRow(board)
                                }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("5chビューア")
        .searchable(text: $searchText, prompt: "板名で検索")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingAddBoard = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("板URLを追加")
            }
            ToolbarItem(placement: .topBarTrailing) {
                EditButton()
            }
        }
        .sheet(isPresented: $showingAddBoard) {
            AddBoardView()
        }
        .refreshable {
            await loadMenu()
        }
        .task {
            if categories.isEmpty {
                await loadMenu()
            }
        }
    }

    // MARK: - 行

    private func boardRow(_ board: Board) -> some View {
        NavigationLink(value: Route.board(board)) {
            HStack {
                Text(board.name)
                Spacer()
                Button {
                    store.toggleFavoriteBoard(board)
                } label: {
                    Image(systemName: store.isFavoriteBoard(board) ? "star.fill" : "star")
                        .foregroundStyle(store.isFavoriteBoard(board) ? .yellow : .secondary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(store.isFavoriteBoard(board) ? "お気に入りから外す" : "お気に入りに追加")
            }
        }
    }

    private func threadFavoriteRow(_ favorite: ThreadFavorite) -> some View {
        let unread = store.unreadCount(identity: favorite.identity,
                                        lastResCount: favorite.lastResCount)
        return NavigationLink(value: Route.thread(favorite.target)) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(favorite.title)
                        .lineLimit(2)
                    Text("\(favorite.boardName) ・ \(favorite.lastResCount)レス")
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
            }
        }
    }

    // MARK: - 検索

    private var searchResultsSection: some View {
        let query = searchText
        var seen: Set<String> = []
        var results: [Board] = []
        let all = store.favorites + BBSClient.pinkHallOfFame
            + categories.flatMap { $0.boards }
        for board in all where board.name.contains(query) {
            if seen.insert(board.id).inserted {
                results.append(board)
            }
        }
        return Section("検索結果") {
            if results.isEmpty {
                Text("該当する板がありません")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(results) { board in
                    boardRow(board)
                }
            }
        }
    }

    // MARK: - 取得

    private func loadMenu() async {
        isLoading = true
        defer { isLoading = false }
        do {
            categories = try await BBSClient.shared.fetchBoardMenu()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// 板URL手動追加。追加した板はお気に入り板に入る。
struct AddBoardView: View {
    @EnvironmentObject private var store: UserDataStore
    @Environment(\.dismiss) private var dismiss

    @State private var urlText = ""
    @State private var isResolving = false
    @State private var errorMessage: String? = nil

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("https://egg.5ch.io/android/", text: $urlText)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("板URL")
                } footer: {
                    Text("5ch / bbspink の板URLを貼り付けてください。追加した板はお気に入り板に入ります。")
                }
                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("板を追加")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("追加") {
                        Task { await add() }
                    }
                    .disabled(urlText.isEmpty || isResolving)
                }
            }
        }
    }

    private func add() async {
        isResolving = true
        defer { isResolving = false }
        do {
            let board = try await BBSClient.shared.resolveBoard(urlString: urlText)
            store.addFavoriteBoard(board)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
