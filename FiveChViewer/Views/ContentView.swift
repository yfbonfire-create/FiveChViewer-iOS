import SwiftUI

/// 板一覧タブ / 履歴タブ共通の遷移先。
enum Route: Hashable {
    case board(Board)
    case thread(ThreadTarget)
}

struct ContentView: View {
    var body: some View {
        TabView {
            BoardsTab()
                .tabItem {
                    Label("板一覧", systemImage: "list.bullet")
                }
            HistoryTab()
                .tabItem {
                    Label("履歴", systemImage: "clock")
                }
            NavigationStack {
                SettingsView()
            }
            .tabItem {
                Label("設定", systemImage: "gearshape")
            }
        }
    }
}

/// 板一覧タブ。ホームボタンで path を空にして板一覧へ戻る。
struct BoardsTab: View {
    @State private var path: [Route] = []

    var body: some View {
        NavigationStack(path: $path) {
            BoardListView()
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .board(let board):
                        ThreadListView(board: board, path: $path)
                    case .thread(let target):
                        ThreadView(target: target, homeAction: { path.removeAll() })
                    }
                }
        }
    }
}

/// 履歴タブ。
struct HistoryTab: View {
    @State private var path: [Route] = []

    var body: some View {
        NavigationStack(path: $path) {
            HistoryView()
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .board(let board):
                        ThreadListView(board: board, path: $path)
                    case .thread(let target):
                        ThreadView(target: target, homeAction: { path.removeAll() })
                    }
                }
        }
    }
}
