import SwiftUI

struct ThreadView: View {
    let target: ThreadTarget
    var homeAction: (() -> Void)? = nil

    @EnvironmentObject private var store: UserDataStore

    @State private var posts: [Post] = []
    @State private var threadTitle: String? = nil
    @State private var isLoading = false
    @State private var errorMessage: String? = nil
    /// 開いた時点の既読位置 (未読の先頭ジャンプ用)。
    @State private var initialLastRead = 0
    /// 画面に表示された最大レス番号。離脱時に既読位置として保存する。
    @State private var maxSeen = 0
    @State private var scrollTarget: Int? = nil
    @State private var anchorPost: Post? = nil

    private var currentTarget: ThreadTarget {
        var t = target
        if let threadTitle, !threadTitle.isEmpty { t.title = threadTitle }
        return t
    }

    var body: some View {
        Group {
            if isLoading && posts.isEmpty {
                ProgressView("スレッドを取得中…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let errorMessage, posts.isEmpty {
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
                threadScrollView
            }
        }
        .navigationTitle(threadTitle ?? target.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    store.toggleThreadFavorite(currentTarget, resCount: posts.count)
                } label: {
                    Image(systemName: store.isThreadFavorite(target) ? "star.fill" : "star")
                        .foregroundStyle(store.isThreadFavorite(target) ? .yellow : .primary)
                }
                .accessibilityLabel(store.isThreadFavorite(target) ? "お気に入りから外す" : "お気に入りに追加")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await load(isRefresh: true) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .accessibilityLabel("再取得")
            }
            if let homeAction {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: homeAction) {
                        Image(systemName: "house")
                    }
                    .accessibilityLabel("板一覧へ戻る")
                }
            }
        }
        .sheet(item: $anchorPost) { post in
            NavigationStack {
                ScrollView {
                    PostRow(post: post)
                        .padding()
                }
                .navigationTitle(">>\(post.number)")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("閉じる") { anchorPost = nil }
                    }
                }
            }
            .presentationDetents([.medium, .large])
            .environment(\.openURL, OpenURLAction { url in
                handleURL(url)
            })
        }
        .task {
            if posts.isEmpty {
                await load()
            }
        }
        .onDisappear {
            savePosition()
        }
    }

    // MARK: - 本文スクロール

    private var threadScrollView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    Text(threadTitle ?? target.title)
                        .font(.headline)
                        .padding(.horizontal)
                        .padding(.vertical, 10)

                    ForEach(posts) { post in
                        PostRow(post: post)
                            .padding(.horizontal)
                            .padding(.vertical, 6)
                            .id(post.number)
                            .onAppear { noteSeen(post.number) }
                        Divider()
                    }

                    // 末尾到達検知用。これが見えたら未読は0になる。
                    Color.clear
                        .frame(height: 1)
                        .onAppear {
                            if !posts.isEmpty { maxSeen = posts.count }
                        }
                }
            }
            .environment(\.openURL, OpenURLAction { url in
                handleURL(url)
            })
            .onChange(of: scrollTarget) { _, newValue in
                guard let number = newValue else { return }
                withAnimation {
                    proxy.scrollTo(number, anchor: .top)
                }
                scrollTarget = nil
            }
            .safeAreaInset(edge: .bottom) {
                bottomBar
            }
        }
    }

    private var bottomBar: some View {
        HStack(spacing: 16) {
            Button("未読の先頭へ") {
                let firstUnread = min(initialLastRead + 1, max(posts.count, 1))
                scrollTarget = firstUnread
            }
            .disabled(posts.isEmpty)

            Spacer()

            Button("スレの最後へ") {
                if let last = posts.last {
                    scrollTarget = last.number
                    maxSeen = posts.count
                }
            }
            .disabled(posts.isEmpty)
        }
        .font(.subheadline)
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(.bar)
    }

    // MARK: - 動作

    private func handleURL(_ url: URL) -> OpenURLAction.Result {
        if url.scheme == "anchor",
           let host = url.host,
           let number = Int(host) {
            anchorPost = posts.first { $0.number == number }
            return .handled
        }
        return .systemAction
    }

    private func noteSeen(_ number: Int) {
        if number > maxSeen { maxSeen = number }
    }

    private func savePosition() {
        guard !posts.isEmpty else { return }
        store.saveReadPosition(currentTarget, lastReadRes: maxSeen, totalRes: posts.count)
    }

    private func load(isRefresh: Bool = false) async {
        if isRefresh { savePosition() }
        isLoading = true
        defer { isLoading = false }
        do {
            let result = try await BBSClient.shared.fetchThread(target: target)
            posts = result.posts
            threadTitle = result.title ?? target.title
            errorMessage = nil

            let position = store.readPosition(identity: target.identity)
            initialLastRead = position?.lastReadRes ?? 0
            maxSeen = max(maxSeen, initialLastRead)

            store.recordHistory(currentTarget, resCount: posts.count)

            // 初回表示時は未読の先頭へスクロールする
            if !isRefresh, initialLastRead > 0, initialLastRead < posts.count {
                try? await Task.sleep(nanoseconds: 150_000_000)
                scrollTarget = initialLastRead + 1
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - レス1件

struct PostRow: View {
    let post: Post

    @EnvironmentObject private var store: UserDataStore
    @State private var revealed = false

    var body: some View {
        if store.isNG(post) && !revealed {
            if store.settings.hideNg {
                EmptyView()
            } else {
                Button {
                    revealed = true
                } label: {
                    HStack {
                        Text("\(post.number)")
                            .font(.caption.bold())
                        Text("NG (タップで表示)")
                            .font(.caption)
                        Spacer()
                    }
                    .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                header
                Text(Self.attributedBody(post.body))
                    .font(.system(size: CGFloat(store.settings.fontSize)))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contextMenu {
                if let posterID = post.posterID {
                    Button {
                        store.addNGRule(kind: .id, pattern: posterID)
                    } label: {
                        Label("このIDをNGに追加", systemImage: "hand.raised")
                    }
                }
                Button {
                    store.addNGRule(kind: .name, pattern: post.name)
                } label: {
                    Label("この名前をNGに追加", systemImage: "hand.raised")
                }
            }
        }
    }

    private var header: some View {
        let headerSize = CGFloat(max(store.settings.fontSize - 2, 11))
        return VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 6) {
                Text("\(post.number)")
                    .font(.system(size: headerSize, weight: .bold))
                Text(post.name)
                    .font(.system(size: headerSize, weight: .semibold))
                    .foregroundStyle(.green)
                if !post.mail.isEmpty {
                    Text("[\(post.mail)]")
                        .font(.system(size: headerSize))
                        .foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 6) {
                Text(post.dateText)
                if let posterID = post.posterID {
                    Text("ID:\(posterID)")
                }
            }
            .font(.system(size: headerSize))
            .foregroundStyle(.secondary)
        }
    }

    /// >>N アンカーと URL をリンク化した本文を作る。
    /// アンカーは anchor://N 形式にして ThreadView 側でポップアップ表示する。
    static func attributedBody(_ body: String) -> AttributedString {
        let pattern = #">>(\d+)(?:-\d+)?|https?://[^\s<>"]+"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return AttributedString(body)
        }
        let nsBody = body as NSString
        var result = AttributedString()
        var cursor = 0
        let matches = regex.matches(in: body,
                                    range: NSRange(location: 0, length: nsBody.length))
        for match in matches {
            if match.range.location > cursor {
                let plain = nsBody.substring(
                    with: NSRange(location: cursor,
                                  length: match.range.location - cursor))
                result += AttributedString(plain)
            }
            var segment = AttributedString(nsBody.substring(with: match.range))
            if match.range(at: 1).location != NSNotFound {
                let number = nsBody.substring(with: match.range(at: 1))
                segment.link = URL(string: "anchor://\(number)")
            } else {
                segment.link = URL(string: nsBody.substring(with: match.range))
            }
            segment.foregroundColor = .blue
            result += segment
            cursor = match.range.location + match.range.length
        }
        if cursor < nsBody.length {
            result += AttributedString(nsBody.substring(from: cursor))
        }
        return result
    }
}
