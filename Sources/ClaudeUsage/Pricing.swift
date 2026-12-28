import Foundation

/// USD per million tokens.
struct Price: Codable {
    var input, cacheWrite5m, cacheWrite1h, cacheRead, output: Double
    /// Some models (Haiku 5.5) charge more when the prompt is long: above `tierAbove` prompt tokens `tier` applies.
    var tierAbove: Int? = nil
    var tier: TierPrice? = nil
}

struct TierPrice: Codable {
    var input, cacheWrite5m, cacheWrite1h, cacheRead, output: Double
}

/// Raw token counts of one call, everything a price needs.
struct TokenUse: Codable, Hashable {
    var input = 0, cw5 = 0, cw1h = 0, cacheRead = 0, output = 0, webSearch = 0
    var fast = false, usGeo = false
}

/// Where prices come from: LiteLLM's public price list (fetched at most once a day, cached on disk),
/// falling back to the table built into the app. Prices are applied when a total is shown,
/// so a new price list reprices history too.
final class PriceBook: @unchecked Sendable {
    static let shared = PriceBook()
    static let remoteURL = URL(string: "https://raw.githubusercontent.com/BerriAI/litellm/main/model_prices_and_context_window.json")!
    static let builtInDate = "2026-12-28"
    static let webSearchUSD = 10.0 / 1000

    private struct RemoteFile: Codable { var fetchedAt: Date; var models: [String: Price] }

    private let lock = NSLock()
    private var remote: [String: Price] = [:]
    private var remoteFetchedAt: Date?
    private var cache: [String: (Price, Bool)?] = [:]
    private let file: URL

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ClaudeUsage", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        file = dir.appendingPathComponent("prices.json")
        if let raw = try? Data(contentsOf: file), let f = try? JSONDecoder().decode(RemoteFile.self, from: raw) {
            remote = f.models; remoteFetchedAt = f.fetchedAt
        }
    }

    var fetchedAt: Date? { lock.lock(); defer { lock.unlock() }; return remoteFetchedAt }
    var remoteModelCount: Int { lock.lock(); defer { lock.unlock() }; return remote.count }

    func isStale(maxAge: TimeInterval = 24 * 3600) -> Bool {
        guard let at = fetchedAt else { return true }
        return Date().timeIntervalSince(at) > maxAge
    }

    /// Downloads the LiteLLM list and keeps its Claude entries. Returns true when prices changed.
    func update() async -> Bool {
        var req = URLRequest(url: Self.remoteURL, timeoutInterval: 30)
        req.setValue("claude-usage (macOS app)", forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return false }
        var models: [String: Price] = [:]
        for (key, value) in obj where key.hasPrefix("claude-") {
            guard let e = value as? [String: Any], (e["litellm_provider"] as? String) == "anthropic",
                  let p = Self.parse(e) else { continue }
            models[key] = p
        }
        guard models.count >= 5 else { return false }   // a broken download never replaces good prices
        let changed = apply(models)
        if let raw = try? JSONEncoder().encode(RemoteFile(fetchedAt: Date(), models: models)) { try? raw.write(to: file, options: .atomic) }
        return changed
    }

    private func apply(_ models: [String: Price]) -> Bool {
        lock.lock(); defer { lock.unlock() }
        let enc = JSONEncoder(); enc.outputFormatting = .sortedKeys
        let changed = (try? enc.encode(models)) != (try? enc.encode(remote))
        remote = models; remoteFetchedAt = Date(); cache = [:]
        return changed
    }

    private static func parse(_ e: [String: Any]) -> Price? {
        func d(_ k: String) -> Double? { ((e[k] as? NSNumber)?.doubleValue).map { $0 * 1_000_000 } }
        guard let input = d("input_cost_per_token"), let output = d("output_cost_per_token") else { return nil }
        var p = Price(input: input,
                      cacheWrite5m: d("cache_creation_input_token_cost") ?? input * 1.25,
                      cacheWrite1h: d("cache_creation_input_token_cost_above_1hr") ?? input * 2,
                      cacheRead: d("cache_read_input_token_cost") ?? input * 0.1,
                      output: output)
        // Prompt-length tiers are written as "..._above_100k_tokens".
        if let key = e.keys.first(where: { $0.hasPrefix("input_cost_per_token_above_") && $0.hasSuffix("k_tokens") }),
           let n = Int(key.dropFirst("input_cost_per_token_above_".count).dropLast("k_tokens".count)),
           let tIn = d(key) {
            let sfx = "_above_\(n)k_tokens"
            p.tierAbove = n * 1000
            p.tier = TierPrice(input: tIn,
                               cacheWrite5m: d("cache_creation_input_token_cost" + sfx) ?? tIn * 1.25,
                               cacheWrite1h: d("cache_creation_input_token_cost_above_1hr" + sfx) ?? tIn * 2,
                               cacheRead: d("cache_read_input_token_cost" + sfx) ?? tIn * 0.1,
                               output: d("output_cost_per_token" + sfx) ?? p.output)
        }
        return p
    }

    /// (price, estimated) for a model id as it appears in transcripts, or nil when unknown.
    func price(for model: String) -> (Price, Bool)? {
        lock.lock(); defer { lock.unlock() }
        if let hit = cache[model] { return hit }
        var id = model
        if let slash = id.lastIndex(of: "/") { id = String(id[id.index(after: slash)...]) }   // azure_ai/claude-...
        if let r = id.range(of: "anthropic.") { id = String(id[r.upperBound...]) }               // us.anthropic.claude-...
        if let r = id.range(of: #"-v\d+(:\d+)?$"#, options: .regularExpression) { id.removeSubrange(r) }
        var result: (Price, Bool)? = nil
        if let p = remote[id] {
            result = (p, false)
        } else if let key = remote.keys.filter({ id.hasPrefix($0 + "-") }).max(by: { $0.count < $1.count }) {
            result = (remote[key]!, false)
        } else if let row = BuiltIn.table.first(where: { id == $0.0 || id.hasPrefix($0.0 + "-") }) {
            result = (row.1, false)
        } else if let fam = BuiltIn.familyFallback.first(where: { id.contains($0.0) }),
                  let row = BuiltIn.table.first(where: { $0.0 == fam.1 }) {
            result = (remote[fam.1] ?? row.1, true)
        }
        cache[model] = result
        return result
    }

    struct Cost { var input = 0.0, cacheWrite = 0.0, cacheRead = 0.0, output = 0.0; var total: Double { input + cacheWrite + cacheRead + output } }

    func cost(model: String, _ u: TokenUse) -> (cost: Cost, priced: Bool, estimated: Bool) {
        guard let (p, est) = price(for: model) else { return (Cost(), false, false) }
        var r = (input: p.input, cw5: p.cacheWrite5m, cw1h: p.cacheWrite1h, cr: p.cacheRead, out: p.output)
        if let above = p.tierAbove, let t = p.tier, u.input + u.cw5 + u.cw1h + u.cacheRead > above {
            r = (t.input, t.cacheWrite5m, t.cacheWrite1h, t.cacheRead, t.output)
        }
        var m = 1.0 / 1_000_000
        if u.fast { m *= BuiltIn.fastMultiplier(model) }
        if u.usGeo { m *= 1.1 }
        var c = Cost()
        c.input = Double(u.input) * r.input * m
        c.cacheWrite = (Double(u.cw5) * r.cw5 + Double(u.cw1h) * r.cw1h) * m
        c.cacheRead = Double(u.cacheRead) * r.cr * m
        c.output = Double(u.output) * r.out * m + Double(u.webSearch) * Self.webSearchUSD
        return (c, true, est)
    }
}

/// Claude API list prices built into the app
/// (platform.claude.com/docs/en/about-claude/pricing, read 2026-12-28). Used when the LiteLLM list is off or lacks a model.
enum BuiltIn {
    private static func p(_ i: Double, _ w5: Double, _ w1: Double, _ r: Double, _ o: Double) -> Price {
        Price(input: i, cacheWrite5m: w5, cacheWrite1h: w1, cacheRead: r, output: o)
    }

    // Longest prefix first, so dated or suffixed IDs still resolve.
    static let table: [(String, Price)] = [
        ("claude-fable-5-2", p(8, 10, 16, 0.2, 40)), ("claude-mythos-5-2", p(8, 10, 16, 0.2, 40)),
        ("claude-fable-5-1", p(10, 12.5, 20, 0.25, 50)), ("claude-mythos-5-1", p(10, 12.5, 20, 0.25, 50)),
        ("claude-fable-5", p(10, 12.5, 20, 1, 50)), ("claude-mythos-5", p(10, 12.5, 20, 1, 50)),
        ("claude-opus-5-6", p(4, 5, 8, 0.2, 20)), ("claude-opus-5-5", p(4, 5, 8, 0.2, 20)),
        ("claude-opus-5", p(5, 6.25, 10, 0.5, 25)), ("claude-opus-4-8", p(5, 6.25, 10, 0.5, 25)),
        ("claude-opus-4-7", p(5, 6.25, 10, 0.5, 25)), ("claude-opus-4-6", p(5, 6.25, 10, 0.5, 25)),
        ("claude-opus-4-5", p(5, 6.25, 10, 0.5, 25)), ("claude-opus-4-1", p(15, 18.75, 30, 1.5, 75)),
        ("claude-opus-4", p(15, 18.75, 30, 1.5, 75)),
        ("claude-sonnet-5-6", p(2, 2.5, 4, 0.1, 10)), ("claude-sonnet-5-5", p(2, 2.5, 4, 0.1, 10)),
        ("claude-sonnet-5", p(2, 2.5, 4, 0.2, 10)), ("claude-sonnet-4-6", p(3, 3.75, 6, 0.3, 15)),
        ("claude-sonnet-4-5", p(3, 3.75, 6, 0.3, 15)), ("claude-sonnet-4", p(3, 3.75, 6, 0.3, 15)),
        ("claude-haiku-5-5", Price(input: 0.1, cacheWrite5m: 0.125, cacheWrite1h: 0.2, cacheRead: 0.01, output: 0.5,
                                   tierAbove: 100_000, tier: TierPrice(input: 0.5, cacheWrite5m: 0.625, cacheWrite1h: 1, cacheRead: 0.05, output: 2.5))),
        ("claude-haiku-4-5", p(1, 1.25, 2, 0.1, 5)),
    ].sorted { $0.0.count > $1.0.count }

    static let familyFallback: [(String, String)] = [
        ("fable", "claude-fable-5-2"), ("mythos", "claude-mythos-5-2"), ("opus", "claude-opus-5-6"),
        ("sonnet", "claude-sonnet-5-6"), ("haiku", "claude-haiku-5-5"),
    ]

    /// Fast mode costs twice the standard price on the models that offer it.
    static func fastMultiplier(_ model: String) -> Double {
        ["opus-5-6", "opus-5-5", "opus-5", "fable-5-2", "mythos-5-2"].contains { model.contains($0) } ? 2 : 1
    }
}
