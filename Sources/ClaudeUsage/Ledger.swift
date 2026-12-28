import Foundation

/// One billed API call, as read from a Claude Code transcript.
struct UsageRecord: Codable, Hashable {
    let id: String
    let ts: Double          // ms since epoch
    let day: Int            // local yyyymmdd
    let source: String      // raw transcript entrypoint: t3-code, sdk-ts, cli, claude-vscode...
    let model: String
    let project: String
    let session: String
    let use: TokenUse       // raw counts, kept so a new price list reprices history
    var input: Int { use.input }
    var cacheWrite: Int { use.cw5 + use.cw1h }
    var cacheRead: Int { use.cacheRead }
    var output: Int { use.output }
    var tokens: Int { input + cacheWrite + cacheRead + output }
    var usd = 0.0, usdInput = 0.0, usdCacheWrite = 0.0, usdCacheRead = 0.0, usdOutput = 0.0
    var priced = false, estimated = false

    mutating func reprice(_ book: PriceBook = .shared) {
        let (c, p, e) = book.cost(model: model, use)
        usd = c.total; usdInput = c.input; usdCacheWrite = c.cacheWrite; usdCacheRead = c.cacheRead; usdOutput = c.output
        priced = p; estimated = e
    }
}

/// A LiteLLM "Budget has been exceeded" answer from an API gateway: the gateway's own spend count at that moment.
struct Anchor: Codable, Hashable {
    let ts: Double
    let cost: Double
    let maxBudget: Double
}

private struct LedgerFile: Codable {
    var version = LedgerFile.currentVersion
    static let currentVersion = 3
    var offsets: [String: Int64] = [:]
    var records: [UsageRecord] = []
    var anchors: [Anchor] = []
}

/// Reads ~/.claude/projects incrementally and keeps every call it has seen in its own ledger,
/// so history survives Claude Code deleting transcripts older than 30 days.
final class Ledger: @unchecked Sendable {
    let root: URL
    private let file: URL
    private var data = LedgerFile()
    private var ids = Set<String>()
    private var anchorKeys = Set<String>()

    init() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        root = home.appendingPathComponent(".claude/projects", isDirectory: true)
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ClaudeUsage", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        file = dir.appendingPathComponent("ledger.json")
        if let raw = try? Data(contentsOf: file), let decoded = try? JSONDecoder().decode(LedgerFile.self, from: raw),
           decoded.version == LedgerFile.currentVersion {
            data = decoded
            reprice()
            ids = Set(decoded.records.map(\.id))
            anchorKeys = Set(decoded.anchors.map { "\($0.ts)|\($0.cost)" })
        }
    }

    var records: [UsageRecord] { data.records }
    var anchors: [Anchor] { data.anchors }

    /// Applies the current prices to every call (after a price list update).
    func reprice() {
        for i in data.records.indices { data.records[i].reprice() }
    }

    /// Reads only bytes appended since the last scan. Returns the number of new records.
    @discardableResult
    func scan() -> Int {
        var added = 0
        var changed = false
        let fm = FileManager.default
        guard let walker = fm.enumerator(at: root, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey]) else { return 0 }
        let parser = LineParser()
        for case let url as URL in walker where url.pathExtension == "jsonl" {
            let path = url.path
            guard let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize.map(Int64.init) else { continue }
            var offset = data.offsets[path] ?? 0
            if size < offset { offset = 0 }
            if size == offset { continue }
            guard let fh = try? FileHandle(forReadingFrom: url) else { continue }
            defer { try? fh.close() }
            try? fh.seek(toOffset: UInt64(offset))
            // Stream in 4 MB chunks so a huge transcript never sits in memory whole.
            var carry = Data()
            var consumed: Int64 = 0
            while autoreleasepool(invoking: { () -> Bool in
                guard let chunk = try? fh.read(upToCount: 4 << 20), !chunk.isEmpty else { return false }
                var buf = carry
                buf.append(chunk)
                guard let lastNL = buf.lastIndex(of: 0x0A) else { carry = buf; return true }
                let complete = buf[buf.startIndex...lastNL]
                for line in complete.split(separator: 0x0A, omittingEmptySubsequences: true) {
                    switch parser.parse(line) {
                    case .record(let r):
                        if ids.insert(r.id).inserted { data.records.append(r); added += 1 }
                    case .anchor(let a):
                        if anchorKeys.insert("\(a.ts)|\(a.cost)").inserted { data.anchors.append(a); changed = true }
                    case .none:
                        break
                    }
                }
                consumed += Int64(complete.count)
                carry = Data(buf[buf.index(after: lastNL)...])
                return true
            }) {}
            // A half-written last line stays unread until the next scan.
            if consumed > 0 { data.offsets[path] = offset + consumed; changed = true }
        }
        if changed { save() }
        return added
    }

    private func save() {
        guard let raw = try? JSONEncoder().encode(data) else { return }
        try? raw.write(to: file, options: .atomic)
    }
}

/// Turns one transcript line into a record or a gateway budget anchor.
final class LineParser {
    enum Result { case record(UsageRecord), anchor(Anchor), none }

    private let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private let isoPlain = ISO8601DateFormatter()
    private let calendar = Calendar.current
    private let home = FileManager.default.homeDirectoryForCurrentUser.path
    private var projectCache: [String: String] = [:]

    private static let usageTag = Data("\"usage\"".utf8)
    private static let budgetTag = Data("Budget has been exceeded".utf8)

    func parse(_ bytes: Data) -> Result {
        if bytes.range(of: Self.budgetTag) != nil { return parseAnchor(bytes) }
        guard bytes.range(of: Self.usageTag) != nil,
              let obj = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any],
              let msg = obj["message"] as? [String: Any],
              let usage = msg["usage"] as? [String: Any],
              let model = msg["model"] as? String, model != "<synthetic>",
              let tsString = obj["timestamp"] as? String,
              let date = iso.date(from: tsString) ?? isoPlain.date(from: tsString)
        else { return .none }

        func int(_ d: [String: Any]?, _ k: String) -> Int { (d?[k] as? NSNumber)?.intValue ?? 0 }
        let cwTotal = int(usage, "cache_creation_input_tokens")
        let cc = usage["cache_creation"] as? [String: Any]
        let cw1h = int(cc, "ephemeral_1h_input_tokens")
        let cw5 = cc?["ephemeral_5m_input_tokens"] != nil ? int(cc, "ephemeral_5m_input_tokens") : max(0, cwTotal - cw1h)
        let input = int(usage, "input_tokens")
        let cacheRead = int(usage, "cache_read_input_tokens")
        let output = int(usage, "output_tokens")
        let web = int(usage["server_tool_use"] as? [String: Any], "web_search_requests")
        let use = TokenUse(input: input, cw5: cw5, cw1h: cw1h, cacheRead: cacheRead, output: output, webSearch: web,
                           fast: (usage["speed"] as? String) == "fast", usGeo: (usage["inference_geo"] as? String) == "us")

        let msgId = msg["id"] as? String ?? ""
        let reqId = obj["requestId"] as? String ?? ""
        let ms = date.timeIntervalSince1970 * 1000
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let day = (comps.year ?? 0) * 10000 + (comps.month ?? 0) * 100 + (comps.day ?? 0)
        let entry = obj["entrypoint"] as? String ?? ""
        var record = UsageRecord(
            id: "\(msgId)|\(reqId)|\(msgId.isEmpty ? String(ms) : "")",
            ts: ms, day: day, source: entry, model: model,
            project: project(obj["cwd"] as? String), session: obj["sessionId"] as? String ?? "", use: use)
        record.reprice()
        return .record(record)
    }

    private func parseAnchor(_ bytes: Data) -> Result {
        guard let obj = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any],
              let tsString = obj["timestamp"] as? String,
              let date = iso.date(from: tsString) ?? isoPlain.date(from: tsString),
              let text = String(data: bytes, encoding: .utf8),
              let cost = capture(text, #"Current cost: ([0-9.]+)"#),
              let maxBudget = capture(text, #"Max budget: ([0-9.]+)"#)
        else { return .none }
        return .anchor(Anchor(ts: date.timeIntervalSince1970 * 1000, cost: cost, maxBudget: maxBudget))
    }

    private func capture(_ text: String, _ pattern: String) -> Double? {
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let r = Range(m.range(at: 1), in: text) else { return nil }
        return Double(text[r].trimmingCharacters(in: CharacterSet(charactersIn: ".")))
    }

    /// A short label for where the session ran: repo plus ticket worktree, T3 scratch slug...
    private func project(_ cwd: String?) -> String {
        guard let cwd, !cwd.isEmpty else { return "—" }
        if let hit = projectCache[cwd] { return hit }
        var rel = cwd.hasPrefix(home) ? String(cwd.dropFirst(home.count + 1)) : cwd
        var label: String
        let parts = rel.split(separator: "/").map(String.init)
        if let i = parts.firstIndex(of: ".worktrees"), i > 0, i + 1 < parts.count {
            label = "\(parts[i - 1]) · \(parts[i + 1])"
        } else if rel.hasPrefix(".t3/worktrees/"), parts.count > 3 {
            label = "t3 worktree · \(parts[3])"
        } else if rel.hasPrefix(".t3/scratch/"), parts.count > 2 {
            var slug = parts[2]
            if slug.count > 11 { slug = String(slug.dropFirst(11)) }      // drop yyyy-mm-dd-
            if let r = slug.range(of: #"-[0-9a-f]{8}$"#, options: .regularExpression) { slug.removeSubrange(r) }
            label = "t3 scratch · \(slug.prefix(48))"
        } else if rel.contains("t3code-claude-title") {
            label = "t3 · titles"
        } else if rel.hasPrefix("/private") || rel.hasPrefix("/tmp") || rel.hasPrefix("/var") {
            label = "(temp)"
        } else if parts.first == "Projects", parts.count > 1 {
            label = parts[1]
        } else {
            rel = parts.suffix(2).joined(separator: "/")
            label = rel.isEmpty ? cwd : rel
        }
        projectCache[cwd] = label
        return label
    }
}
