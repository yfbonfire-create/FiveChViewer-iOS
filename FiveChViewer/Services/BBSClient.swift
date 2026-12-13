import Foundation

enum BBSError: LocalizedError {
    case badURL(String)
    case http(Int)
    case empty
    case notABoard

    var errorDescription: String? {
        switch self {
        case .badURL(let s): return "URLが不正です: \(s)"
        case .http(let code): return "サーバーエラー (HTTP \(code))"
        case .empty: return "データを取得できませんでした"
        case .notABoard: return "5ch / bbspink の板URLではありません"
        }
    }
}

/// 5ch / bbspink への読み取り専用アクセス。
struct BBSClient {
    static let shared = BBSClient()

    /// 専用ブラウザ形式の User-Agent (一部 UA は弾かれるため)。
    private let userAgent = "Monazilla/1.00 (FiveChViewer/1.0)"

    /// pink チャンネル殿堂入り板。
    /// pink には機械可読な全板カタログが無いため、公式殿堂入り板を
    /// 内蔵し、それ以外は板URLの手動追加で対応する。
    static let pinkHallOfFame: [Board] = [
        Board(site: .pink, server: "mercury.bbspink.com", dir: "avideo", name: "AV総合"),
        Board(site: .pink, server: "mercury.bbspink.com", dir: "avideo2", name: "AV女優"),
        Board(site: .pink, server: "phoebe.bbspink.com", dir: "nuki", name: "へるす"),
        Board(site: .pink, server: "phoebe.bbspink.com", dir: "soap", name: "ソープ"),
        Board(site: .pink, server: "mercury.bbspink.com", dir: "adultsite", name: "アダルトサイト"),
        Board(site: .pink, server: "phoebe.bbspink.com", dir: "pinkplus", name: "PINKニュース速報＋"),
        Board(site: .pink, server: "mercury.bbspink.com", dir: "801", name: "801"),
        Board(site: .pink, server: "phoebe.bbspink.com", dir: "gaysaloon", name: "同性愛サロン"),
        Board(site: .pink, server: "mercury.bbspink.com", dir: "news4pink", name: "ニュース速報ピンク"),
        Board(site: .pink, server: "phoebe.bbspink.com", dir: "mobpink", name: "大人のモバイル"),
        Board(site: .pink, server: "mercury.bbspink.com", dir: "erodoujin", name: "エロ同人掲示板"),
        Board(site: .pink, server: "mercury.bbspink.com", dir: "eromog2", name: "PINKのなんでも"),
        Board(site: .pink, server: "mercury.bbspink.com", dir: "xvideos", name: "Xvideo"),
        Board(site: .pink, server: "mercury.bbspink.com", dir: "erocomic", name: "エロ漫画小説"),
        Board(site: .pink, server: "mercury.bbspink.com", dir: "pinkqa", name: "pink初心者"),
        Board(site: .pink, server: "phoebe.bbspink.com", dir: "801saloon", name: "801サロン"),
    ]

    // MARK: - 取得

    func fetchBoardMenu() async throws -> [BoardCategory] {
        let candidates = [
            "https://menu.5ch.net/bbsmenu.html",
            "https://menu.5ch.io/bbsmenu.html",
        ]
        var lastError: Error = BBSError.empty
        for urlString in candidates {
            do {
                let html = try await fetchText(urlString)
                let categories = BBSParser.parseBoardMenu(html)
                if !categories.isEmpty { return categories }
                lastError = BBSError.empty
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    func fetchThreads(board: Board) async throws -> [ThreadSummary] {
        let text = try await fetchText("https://\(board.server)/\(board.dir)/subject.txt")
        return BBSParser.parseSubject(text)
    }

    /// dat 全文取得 (v1 では差分取得はしない)。
    func fetchThread(target: ThreadTarget) async throws -> (title: String?, posts: [Post]) {
        let urlString = "https://\(target.server)/\(target.dir)/dat/\(target.threadKey).dat"
        let text = try await fetchText(urlString)
        let parsed = BBSParser.parseDat(text)
        if parsed.posts.isEmpty { throw BBSError.empty }
        return parsed
    }

    /// 貼り付けられた板URLを解決し、SETTING.TXT から正式な板名を読む。
    func resolveBoard(urlString: String) async throws -> Board {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var board = BBSParser.board(fromURLString: trimmed, name: "板") else {
            throw BBSError.notABoard
        }
        if let setting = try? await fetchText("https://\(board.server)/\(board.dir)/SETTING.TXT") {
            for line in setting.split(separator: "\n") {
                if line.hasPrefix("BBS_TITLE=") {
                    let name = String(line.dropFirst("BBS_TITLE=".count))
                        .trimmingCharacters(in: .whitespaces)
                    if !name.isEmpty { board.name = name }
                    break
                }
            }
        }
        if board.name == "板" { board.name = board.dir }
        return board
    }

    // MARK: - 内部

    private func fetchText(_ urlString: String) async throws -> String {
        guard let url = URL(string: urlString) else {
            throw BBSError.badURL(urlString)
        }
        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 30
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            throw BBSError.http(http.statusCode)
        }
        if data.isEmpty { throw BBSError.empty }
        return BBSParser.decodeShiftJIS(data)
    }
}
