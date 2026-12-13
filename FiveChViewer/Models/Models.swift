import Foundation

// MARK: - サイト / 板

enum Site: String, Codable, Hashable {
    case fiveCh = "5ch"
    case pink = "pink"

    var label: String {
        switch self {
        case .fiveCh: return "5ch"
        case .pink: return "pink"
        }
    }
}

/// 板。エクスポート JSON の favorites 要素と同一形式
/// ({"site","server","dir","name"})。
struct Board: Codable, Hashable, Identifiable {
    var site: Site
    /// ホスト名そのもの。例: "egg.5ch.io", "mercury.bbspink.com"
    var server: String
    /// 板ディレクトリ。例: "android", "avideo"
    var dir: String
    var name: String

    var id: String { "\(site.rawValue)/\(server)/\(dir)" }
    var baseURLString: String { "https://\(server)/\(dir)/" }
}

struct BoardCategory: Identifiable {
    var name: String
    var boards: [Board]
    var id: String { name }
}

// MARK: - スレッド / レス

struct ThreadSummary: Identifiable, Hashable {
    var threadKey: String
    var title: String
    var resCount: Int
    var id: String { threadKey }
}

/// スレッド画面へ遷移するための情報一式。
struct ThreadTarget: Hashable {
    var site: Site
    var server: String
    var dir: String
    var boardName: String
    var threadKey: String
    var title: String

    var board: Board {
        Board(site: site, server: server, dir: dir, name: boardName)
    }

    /// 既読位置・履歴・お気に入りの同一性キー。
    var identity: String { "\(site.rawValue)/\(server)/\(dir)/\(threadKey)" }
}

struct Post: Identifiable {
    var number: Int
    var name: String
    var mail: String
    /// "2026/12/13(日) 12:34:56.78" のような日付部分(ID を除く)。
    var dateText: String
    var posterID: String?
    var body: String

    var id: Int { number }
}

// MARK: - NG ルール

enum NGKind: String, Codable, Hashable {
    case word
    case id
    case name

    var label: String {
        switch self {
        case .word: return "NGワード"
        case .id: return "NG ID"
        case .name: return "NG名前"
        }
    }
}

struct NGRule: Codable, Identifiable, Hashable {
    var id: String
    var kind: NGKind
    var pattern: String

    init(id: String = UUID().uuidString, kind: NGKind, pattern: String) {
        self.id = id
        self.kind = kind
        self.pattern = pattern
    }

    private enum CodingKeys: String, CodingKey {
        case id, kind, pattern
    }

    // プロトタイプ側のエクスポートに id が無い場合にも読めるよう任意にする。
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        kind = try container.decode(NGKind.self, forKey: .kind)
        pattern = try container.decode(String.self, forKey: .pattern)
    }
}

// MARK: - ユーザーデータ (muse-5ch-viewer/1 形式と同一)

struct ThreadFavorite: Codable, Hashable, Identifiable {
    var site: Site
    var server: String
    var dir: String
    var boardName: String
    var threadKey: String
    var title: String
    var lastResCount: Int
    /// ISO8601 文字列 (例 "2026-11-10T09:49:26.736Z")。プロトタイプ形式に合わせ文字列で保持。
    var createdAt: String

    var id: String { identity }
    var identity: String { "\(site.rawValue)/\(server)/\(dir)/\(threadKey)" }

    var target: ThreadTarget {
        ThreadTarget(site: site, server: server, dir: dir,
                     boardName: boardName, threadKey: threadKey, title: title)
    }
}

struct HistoryEntry: Codable, Hashable, Identifiable {
    var site: Site
    var server: String
    var dir: String
    var boardName: String
    var threadKey: String
    var title: String
    var lastResCount: Int
    var viewedAt: String

    var id: String { identity }
    var identity: String { "\(site.rawValue)/\(server)/\(dir)/\(threadKey)" }

    var target: ThreadTarget {
        ThreadTarget(site: site, server: server, dir: dir,
                     boardName: boardName, threadKey: threadKey, title: title)
    }
}

struct ReadPosition: Codable, Hashable, Identifiable {
    var site: Site
    var server: String
    var dir: String
    var threadKey: String
    var lastReadRes: Int
    var totalRes: Int

    var id: String { identity }
    var identity: String { "\(site.rawValue)/\(server)/\(dir)/\(threadKey)" }
}

struct ViewerSettings: Codable, Hashable {
    var fontSize: Int = 15
    var hideNg: Bool = true
}

/// エクスポート / インポート用。Muse スペース版プロトタイプの
/// `muse-5ch-viewer/1` 形式とフィールドを一致させてある。
struct ExportData: Codable {
    var format: String = "muse-5ch-viewer/1"
    var exportedAt: String = ""
    var favorites: [Board] = []
    var threadFavorites: [ThreadFavorite] = []
    var history: [HistoryEntry] = []
    var readPositions: [ReadPosition] = []
    var ngRules: [NGRule] = []
    var settings: ViewerSettings = ViewerSettings()
}

// MARK: - 日時文字列

enum ISODate {
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(secondsFromGMT: 0)
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'"
        return f
    }()

    static func nowString() -> String {
        formatter.string(from: Date())
    }
}
