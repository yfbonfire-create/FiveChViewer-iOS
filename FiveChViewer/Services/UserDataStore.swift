import Foundation
import SwiftUI

/// お気に入り・履歴・既読位置・NGルール・設定の保持と永続化。
/// 保存形式はエクスポート形式 (muse-5ch-viewer/1) そのもの。
@MainActor
final class UserDataStore: ObservableObject {
    @Published var favorites: [Board] = []
    @Published var threadFavorites: [ThreadFavorite] = []
    @Published var history: [HistoryEntry] = []
    @Published var readPositions: [ReadPosition] = []
    @Published var ngRules: [NGRule] = []
    @Published var settings: ViewerSettings = ViewerSettings()

    private let fileURL: URL

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory,
                                            in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("FiveChViewer", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("userdata.json")
        load()
    }

    // MARK: - 永続化

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode(ExportData.self, from: data) else {
            return
        }
        apply(decoded)
    }

    private func apply(_ data: ExportData) {
        favorites = data.favorites
        threadFavorites = data.threadFavorites
        history = data.history
        readPositions = data.readPositions
        ngRules = data.ngRules
        settings = data.settings
    }

    private func currentExportData() -> ExportData {
        ExportData(format: "muse-5ch-viewer/1",
                   exportedAt: ISODate.nowString(),
                   favorites: favorites,
                   threadFavorites: threadFavorites,
                   history: history,
                   readPositions: readPositions,
                   ngRules: ngRules,
                   settings: settings)
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(currentExportData()) else { return }
        try? data.write(to: fileURL, options: [.atomic])
    }

    // MARK: - エクスポート / インポート

    func exportJSONString() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(currentExportData()),
              let text = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return text
    }

    /// 共有シート用に一時ファイルへ書き出す。
    func exportFileURL() -> URL? {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("fivechviewer-export.json")
        do {
            try exportJSONString().write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }

    /// インポートは現在のデータをすべて置き換える (プロトタイプと同じ)。
    func importJSONString(_ text: String) throws {
        guard let data = text.data(using: .utf8) else { throw BBSError.empty }
        let decoded = try JSONDecoder().decode(ExportData.self, from: data)
        apply(decoded)
        save()
    }

    // MARK: - お気に入り板

    func isFavoriteBoard(_ board: Board) -> Bool {
        favorites.contains { $0.id == board.id }
    }

    func toggleFavoriteBoard(_ board: Board) {
        if let index = favorites.firstIndex(where: { $0.id == board.id }) {
            favorites.remove(at: index)
        } else {
            favorites.append(board)
        }
        save()
    }

    func addFavoriteBoard(_ board: Board) {
        if !isFavoriteBoard(board) {
            favorites.append(board)
            save()
        }
    }

    func moveFavoriteBoards(from source: IndexSet, to destination: Int) {
        favorites.move(fromOffsets: source, toOffset: destination)
        save()
    }

    // MARK: - お気に入りスレッド

    func isThreadFavorite(_ target: ThreadTarget) -> Bool {
        threadFavorites.contains { $0.identity == target.identity }
    }

    func toggleThreadFavorite(_ target: ThreadTarget, resCount: Int) {
        if let index = threadFavorites.firstIndex(where: { $0.identity == target.identity }) {
            threadFavorites.remove(at: index)
        } else {
            threadFavorites.insert(
                ThreadFavorite(site: target.site, server: target.server, dir: target.dir,
                               boardName: target.boardName, threadKey: target.threadKey,
                               title: target.title, lastResCount: resCount,
                               createdAt: ISODate.nowString()),
                at: 0)
        }
        save()
    }

    // MARK: - 履歴

    /// スレッドを開いたときに記録する (新しい順、最大200件)。
    func recordHistory(_ target: ThreadTarget, resCount: Int) {
        history.removeAll { $0.identity == target.identity }
        history.insert(
            HistoryEntry(site: target.site, server: target.server, dir: target.dir,
                         boardName: target.boardName, threadKey: target.threadKey,
                         title: target.title, lastResCount: resCount,
                         viewedAt: ISODate.nowString()),
            at: 0)
        if history.count > 200 {
            history = Array(history.prefix(200))
        }
        // お気に入り側のレス数も追随させる
        if let index = threadFavorites.firstIndex(where: { $0.identity == target.identity }) {
            threadFavorites[index].lastResCount = resCount
            threadFavorites[index].title = target.title
        }
        save()
    }

    /// 一括更新の結果をお気に入りスレへ反映する (identity → タイトル/レス数)。
    func updateThreadFavorites(_ updates: [String: (title: String, resCount: Int)]) {
        for index in threadFavorites.indices {
            if let update = updates[threadFavorites[index].identity] {
                threadFavorites[index].title = update.title
                threadFavorites[index].lastResCount = update.resCount
            }
        }
        save()
    }

    func removeHistory(_ entry: HistoryEntry) {
        history.removeAll { $0.identity == entry.identity }
        save()
    }

    func clearHistory() {
        history = []
        save()
    }

    // MARK: - 既読位置 / 未読数

    func readPosition(identity: String) -> ReadPosition? {
        readPositions.first { $0.identity == identity }
    }

    func saveReadPosition(_ target: ThreadTarget, lastReadRes: Int, totalRes: Int) {
        let clamped = min(max(lastReadRes, 0), totalRes)
        if let index = readPositions.firstIndex(where: { $0.identity == target.identity }) {
            // 既読位置は後退させない
            readPositions[index].lastReadRes = max(readPositions[index].lastReadRes, clamped)
            readPositions[index].totalRes = totalRes
        } else {
            readPositions.append(
                ReadPosition(site: target.site, server: target.server, dir: target.dir,
                             threadKey: target.threadKey,
                             lastReadRes: clamped, totalRes: totalRes))
        }
        save()
    }

    /// 未読数。既読位置が無ければ全レス未読として扱う。
    func unreadCount(identity: String, lastResCount: Int) -> Int {
        guard let position = readPosition(identity: identity) else {
            return lastResCount
        }
        return max(0, lastResCount - position.lastReadRes)
    }

    // MARK: - NG ルール

    func addNGRule(kind: NGKind, pattern: String) {
        let trimmed = pattern.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if ngRules.contains(where: { $0.kind == kind && $0.pattern == trimmed }) { return }
        ngRules.append(NGRule(kind: kind, pattern: trimmed))
        save()
    }

    func removeNGRule(_ rule: NGRule) {
        ngRules.removeAll { $0.id == rule.id }
        save()
    }

    func isNG(_ post: Post) -> Bool {
        for rule in ngRules {
            switch rule.kind {
            case .word:
                if post.body.contains(rule.pattern) || post.name.contains(rule.pattern) {
                    return true
                }
            case .id:
                if post.posterID == rule.pattern { return true }
            case .name:
                if post.name.contains(rule.pattern) { return true }
            }
        }
        return false
    }

    // MARK: - 設定

    func updateSettings(_ newSettings: ViewerSettings) {
        settings = newSettings
        save()
    }
}
