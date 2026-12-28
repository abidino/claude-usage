import Foundation

/// USD per million tokens, Claude API list prices
/// (platform.claude.com/docs/en/about-claude/pricing, read 2026-12-28).
struct Price {
    let input, cacheWrite5m, cacheWrite1h, cacheRead, output: Double
    var fast: Double = 1
}

enum Pricing {
    static let source = "platform.claude.com/docs/en/about-claude/pricing"
    static let date = "2026-12-28"
    static let webSearchUSD = 10.0 / 1000

    private static func p(_ i: Double, _ w5: Double, _ w1: Double, _ r: Double, _ o: Double, fast: Double = 1) -> Price {
        Price(input: i, cacheWrite5m: w5, cacheWrite1h: w1, cacheRead: r, output: o, fast: fast)
    }

    // Longest prefix wins, so dated or suffixed IDs still resolve.
    private static let table: [(String, Price)] = [
        ("claude-fable-5-2", p(8, 10, 16, 0.2, 40, fast: 2)),
        ("claude-mythos-5-2", p(8, 10, 16, 0.2, 40, fast: 2)),
        ("claude-fable-5-1", p(10, 12.5, 20, 0.25, 50)),
        ("claude-mythos-5-1", p(10, 12.5, 20, 0.25, 50)),
        ("claude-fable-5", p(10, 12.5, 20, 1, 50)),
        ("claude-mythos-5", p(10, 12.5, 20, 1, 50)),
        ("claude-opus-5-6", p(4, 5, 8, 0.2, 20, fast: 2)),
        ("claude-opus-5-5", p(4, 5, 8, 0.2, 20, fast: 2)),
        ("claude-opus-5", p(5, 6.25, 10, 0.5, 25, fast: 2)),
        ("claude-opus-4-8", p(5, 6.25, 10, 0.5, 25)),
        ("claude-opus-4-7", p(5, 6.25, 10, 0.5, 25)),
        ("claude-opus-4-6", p(5, 6.25, 10, 0.5, 25)),
        ("claude-opus-4-5", p(5, 6.25, 10, 0.5, 25)),
        ("claude-opus-4-1", p(15, 18.75, 30, 1.5, 75)),
        ("claude-opus-4", p(15, 18.75, 30, 1.5, 75)),
        ("claude-sonnet-5-6", p(2, 2.5, 4, 0.1, 10)),
        ("claude-sonnet-5-5", p(2, 2.5, 4, 0.1, 10)),
        ("claude-sonnet-5", p(2, 2.5, 4, 0.2, 10)),
        ("claude-sonnet-4-6", p(3, 3.75, 6, 0.3, 15)),
        ("claude-sonnet-4-5", p(3, 3.75, 6, 0.3, 15)),
        ("claude-sonnet-4", p(3, 3.75, 6, 0.3, 15)),
        ("claude-haiku-5-5", p(0.1, 0.125, 0.2, 0.01, 0.5)),
        ("claude-haiku-4-5", p(1, 1.25, 2, 0.1, 5)),
    ].sorted { $0.0.count > $1.0.count }

    private static let familyFallback: [(String, String)] = [
        ("fable", "claude-fable-5-2"), ("mythos", "claude-mythos-5-2"), ("opus", "claude-opus-5-6"),
        ("sonnet", "claude-sonnet-5-6"), ("haiku", "claude-haiku-5-5"),
    ]

    private static var cache: [String: (Price, Bool)?] = [:]
    private static let lock = NSLock()

    /// (price, estimated) or nil when unknown.
    static func resolve(_ model: String) -> (Price, Bool)? {
        lock.lock(); defer { lock.unlock() }
        if let hit = cache[model] { return hit }
        var id = model
        if let slash = id.lastIndex(of: "/") { id = String(id[id.index(after: slash)...]) }
        if let r = id.range(of: "anthropic.") { id = String(id[r.upperBound...]) }
        var result: (Price, Bool)? = nil
        if let row = table.first(where: { id == $0.0 || id.hasPrefix($0.0 + "-") }) {
            result = (row.1, false)
        } else if let fam = familyFallback.first(where: { id.contains($0.0) }),
                  let row = table.first(where: { $0.0 == fam.1 }) {
            result = (row.1, true)
        }
        cache[model] = result
        return result
    }

    struct Cost { var input = 0.0, cacheWrite = 0.0, cacheRead = 0.0, output = 0.0; var total: Double { input + cacheWrite + cacheRead + output } }

    static func cost(model: String, input: Int, cw5: Int, cw1h: Int, cacheRead: Int, output: Int,
                     webSearch: Int, fast: Bool, usGeo: Bool) -> (Cost, priced: Bool, estimated: Bool) {
        guard var (p, est) = resolve(model) else { return (Cost(), false, false) }
        // Haiku 5.5 is priced by prompt length: above 100K prompt tokens (cache reads and writes included) the long tier applies.
        if p.input == 0.1, p.output == 0.5, input + cw5 + cw1h + cacheRead > 100_000 {
            p = Price(input: 0.5, cacheWrite5m: 0.625, cacheWrite1h: 1, cacheRead: 0.05, output: 2.5)
        }
        _ = est
        var m = 1.0 / 1_000_000
        if fast { m *= p.fast }
        if usGeo { m *= 1.1 }
        var c = Cost()
        c.input = Double(input) * p.input * m
        c.cacheWrite = (Double(cw5) * p.cacheWrite5m + Double(cw1h) * p.cacheWrite1h) * m
        c.cacheRead = Double(cacheRead) * p.cacheRead * m
        c.output = Double(output) * p.output * m + Double(webSearch) * webSearchUSD
        return (c, true, est)
    }
}
