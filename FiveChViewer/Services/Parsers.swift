import Foundation

/// 5ch / bbspink の Shift_JIS (Windows-31J) テキスト解析。
enum BBSParser {

    // MARK: - 文字コード

    /// Windows-31J としてデコードする (.shiftJIS は JIS X 0208 寄りで
    /// NEC 特殊文字などが化けるため)。
    static func decodeShiftJIS(_ data: Data) -> String {
        let cfEncoding = CFStringEncoding(CFStringEncodings.dosJapanese.rawValue)
        let nsEncoding = CFStringConvertEncodingToNSStringEncoding(cfEncoding)
        let encoding = String.Encoding(rawValue: nsEncoding)
        if let text = String(data: data, encoding: encoding) {
            return text
        }
        return String(data: data, encoding: .shiftJIS) ?? ""
    }

    // MARK: - 板一覧 (bbsmenu.html)

    /// `<B>カテゴリ</B>` と `<A HREF=https://egg.5ch.io/android/>Android</A>`
    /// の並びをカテゴリごとに解析する。
    static func parseBoardMenu(_ html: String) -> [BoardCategory] {
        let pattern = #"<B>([^<]+)</B>|<A\s+HREF="?([^"\s>]+)"?[^>]*>([^<]+)</A>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return []
        }
        let nsHTML = html as NSString
        let matches = regex.matches(in: html, range: NSRange(location: 0, length: nsHTML.length))

        var categories: [BoardCategory] = []
        var currentName: String? = nil
        var currentBoards: [Board] = []
        var seenIDs: Set<String> = []

        func flush() {
            if let name = currentName, !currentBoards.isEmpty {
                categories.append(BoardCategory(name: name, boards: currentBoards))
            }
            currentBoards = []
            seenIDs = []
        }

        for match in matches {
            if match.range(at: 1).location != NSNotFound {
                flush()
                currentName = decodeEntities(nsHTML.substring(with: match.range(at: 1)))
                    .trimmingCharacters(in: .whitespaces)
                continue
            }
            guard currentName != nil,
                  match.range(at: 2).location != NSNotFound,
                  match.range(at: 3).location != NSNotFound else { continue }
            let href = nsHTML.substring(with: match.range(at: 2))
            let name = decodeEntities(nsHTML.substring(with: match.range(at: 3)))
                .trimmingCharacters(in: .whitespaces)
            guard let board = board(fromURLString: href, name: name),
                  !seenIDs.contains(board.id) else { continue }
            seenIDs.insert(board.id)
            currentBoards.append(board)
        }
        flush()
        return categories
    }

    /// "https://egg.5ch.io/android/" 形式の URL から板を作る。
    /// 5ch / bbspink 以外のホストは nil。
    static func board(fromURLString urlString: String, name: String) -> Board? {
        guard let url = URL(string: urlString),
              let host = url.host else { return nil }
        let site: Site
        if host.hasSuffix(".bbspink.com") || host == "bbspink.com" {
            site = .pink
        } else if host.contains(".5ch.") || host.hasSuffix("5ch.io") || host.hasSuffix("5ch.net") {
            site = .fiveCh
        } else {
            return nil
        }
        let components = url.pathComponents.filter { $0 != "/" && !$0.isEmpty }
        guard let dir = components.first, !name.isEmpty else { return nil }
        return Board(site: site, server: host, dir: dir, name: name)
    }

    // MARK: - スレッド一覧 (subject.txt)

    /// 各行 "1234567890.dat<>タイトル (123)" を解析する。
    static func parseSubject(_ text: String) -> [ThreadSummary] {
        var result: [ThreadSummary] = []
        for rawLine in text.split(separator: "\n", omittingEmptySubsequences: true) {
            let line = String(rawLine)
            let parts = line.components(separatedBy: "<>")
            guard parts.count >= 2 else { continue }
            var key = parts[0].trimmingCharacters(in: .whitespaces)
            if key.hasSuffix(".dat") { key = String(key.dropLast(4)) }
            guard !key.isEmpty, key.allSatisfy({ $0.isNumber }) else { continue }

            var rest = parts[1...].joined(separator: "<>")
            var resCount = 0
            if rest.hasSuffix(")"),
               let openRange = rest.range(of: " (", options: .backwards) {
                let countText = rest[openRange.upperBound..<rest.index(before: rest.endIndex)]
                if let count = Int(String(countText)) {
                    resCount = count
                    rest = String(rest[..<openRange.lowerBound])
                }
            }
            let title = decodeEntities(rest).trimmingCharacters(in: .whitespaces)
            result.append(ThreadSummary(threadKey: key, title: title, resCount: resCount))
        }
        return result
    }

    // MARK: - スレッド本文 (dat)

    /// 各行 "名前<>メール<>日付 ID:xxx<>本文<>タイトル(1行目のみ)" を解析する。
    static func parseDat(_ text: String) -> (title: String?, posts: [Post]) {
        var title: String? = nil
        var posts: [Post] = []
        var number = 0
        for rawLine in text.split(separator: "\n", omittingEmptySubsequences: true) {
            number += 1
            let fields = String(rawLine).components(separatedBy: "<>")
            guard fields.count >= 4 else { continue }
            let name = cleanInline(fields[0])
            let mail = cleanInline(fields[1])
            let dateAndID = cleanInline(fields[2])
            let body = cleanBody(fields[3])
            if number == 1, fields.count >= 5 {
                let t = cleanInline(fields[4])
                if !t.isEmpty { title = t }
            }

            var dateText = dateAndID
            var posterID: String? = nil
            if let idRange = dateAndID.range(of: "ID:") {
                dateText = String(dateAndID[..<idRange.lowerBound])
                    .trimmingCharacters(in: .whitespaces)
                let rest = dateAndID[idRange.upperBound...]
                let idText = rest.split(separator: " ").first.map(String.init) ?? String(rest)
                posterID = idText.isEmpty ? nil : idText
            }
            posts.append(Post(number: number, name: name, mail: mail,
                              dateText: dateText, posterID: posterID, body: body))
        }
        return (title, posts)
    }

    // MARK: - HTML 断片の掃除

    /// 名前欄など1行テキスト用: タグ除去 + エンティティ復号。
    static func cleanInline(_ raw: String) -> String {
        decodeEntities(stripTags(raw)).trimmingCharacters(in: .whitespaces)
    }

    /// 本文用: <br> を改行にし、タグ除去 + エンティティ復号。
    /// アンカー <a ...>&gt;&gt;1</a> は ">>1" というテキストとして残る。
    static func cleanBody(_ raw: String) -> String {
        var text = raw
        if let brRegex = try? NSRegularExpression(pattern: #"<br\s*/?>"#, options: [.caseInsensitive]) {
            text = brRegex.stringByReplacingMatches(
                in: text,
                range: NSRange(location: 0, length: (text as NSString).length),
                withTemplate: "\n")
        }
        text = decodeEntities(stripTags(text))
        // 連続する空行を詰める
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
            .map { String($0).trimmingCharacters(in: .whitespaces) }
        var collapsed: [String] = []
        for line in lines {
            if line.isEmpty, collapsed.last?.isEmpty == true { continue }
            collapsed.append(line)
        }
        return collapsed.joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func stripTags(_ raw: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: "<[^>]+>") else { return raw }
        return regex.stringByReplacingMatches(
            in: raw,
            range: NSRange(location: 0, length: (raw as NSString).length),
            withTemplate: "")
    }

    static func decodeEntities(_ raw: String) -> String {
        var text = raw
        // 数値文字参照 &#123; / &#x1F600;
        if let regex = try? NSRegularExpression(pattern: #"&#(x[0-9A-Fa-f]+|\d+);"#) {
            let nsText = text as NSString
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))
            for match in matches.reversed() {
                let code = nsText.substring(with: match.range(at: 1))
                let value: UInt32?
                if code.hasPrefix("x") || code.hasPrefix("X") {
                    value = UInt32(code.dropFirst(), radix: 16)
                } else {
                    value = UInt32(code)
                }
                if let value, let scalar = Unicode.Scalar(value) {
                    text = (text as NSString).replacingCharacters(
                        in: match.range, with: String(scalar))
                }
            }
        }
        text = text
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&amp;", with: "&")
        return text
    }
}
