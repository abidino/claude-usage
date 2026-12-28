import Foundation

/// Made-up usage for screenshots and trying the app without transcripts (`--demo`).
enum DemoData {
    private struct RNG { // deterministic, so screenshots are stable
        var state: UInt64
        mutating func next() -> Double {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Double(state >> 11) / Double(1 << 53)
        }
    }

    static func make(now: Date = Date()) -> ([UsageRecord], [Anchor]) {
        var rng = RNG(state: 42)
        let cal = Calendar.current
        let projects: [(String, String, Double)] = [
            ("acme-api · ISSUE-142", "sdk-ts", 1.4), ("acme-api", "t3-code", 1.2), ("web-dashboard", "t3-code", 1.0),
            ("web-dashboard · ISSUE-157", "sdk-ts", 1.1), ("infra-scripts", "cli", 0.5), ("mobile-app", "claude-vscode", 0.35),
            ("t3 scratch · release-notes", "t3-code", 0.6), ("data-pipeline", "t3-code", 0.8),
        ]
        let models = [("claude-opus-5-5", 0.86), ("claude-sonnet-5-5", 0.1), ("claude-haiku-5-5", 0.04)]
        var records: [UsageRecord] = []
        let start = cal.date(byAdding: .day, value: -44, to: cal.startOfDay(for: now))!
        var n = 0
        for dayOffset in 0...44 {
            let day = cal.date(byAdding: .day, value: dayOffset, to: start)!
            let weekday = cal.component(.weekday, from: day)
            let weekend = weekday == 1 || weekday == 7
            let calls = weekend ? Int(rng.next() * 12) : 140 + Int(rng.next() * 220)
            for _ in 0..<calls {
                let hour = 9 + Int(rng.next() * 10)
                var ts = day.addingTimeInterval(Double(hour * 3600) + rng.next() * 3600)
                if ts > now { ts = now.addingTimeInterval(-rng.next() * 3600) }
                let p = projects[Int(rng.next() * Double(projects.count))]
                let r = rng.next()
                let model = r < models[0].1 ? models[0].0 : r < models[0].1 + models[1].1 ? models[1].0 : models[2].0
                let ctx = Int((40_000 + rng.next() * 160_000) * p.2)
                let cacheWrite = rng.next() < 0.12 ? Int(Double(ctx) * 0.3) : Int(rng.next() * 6000)
                let input = 10 + Int(rng.next() * 400)
                let output = 80 + Int(rng.next() * 1500)
                let c = Pricing.cost(model: model, input: input, cw5: cacheWrite, cw1h: 0, cacheRead: ctx, output: output,
                                     webSearch: 0, fast: false, usGeo: false).0
                let comps = cal.dateComponents([.year, .month, .day], from: ts)
                n += 1
                records.append(UsageRecord(
                    id: "demo-\(n)", ts: ts.timeIntervalSince1970 * 1000,
                    day: comps.year! * 10000 + comps.month! * 100 + comps.day!,
                    source: p.1, model: model, project: p.0, session: "s\(Int(rng.next() * 30))",
                    input: input, cacheWrite: cacheWrite, cacheRead: ctx, output: output,
                    usd: c.total, usdInput: c.input, usdCacheWrite: c.cacheWrite, usdCacheRead: c.cacheRead, usdOutput: c.output,
                    priced: true, estimated: false))
            }
        }
        records.sort { $0.ts < $1.ts }
        // Two gateway "budget exceeded" answers this month, counting 6% above the local sum, as real gateways do.
        let monthStart = cal.date(from: cal.dateComponents([.year, .month], from: now))!.timeIntervalSince1970 * 1000
        var anchors: [Anchor] = []
        var cum = 0.0
        var limits = [150.0, 250.0]
        for r in records where r.ts >= monthStart {
            cum += r.usd
            if let next = limits.first, cum * 1.06 >= next {
                anchors.append(Anchor(ts: r.ts, cost: cum * 1.06, maxBudget: next))
                limits.removeFirst()
            }
        }
        return (records, anchors)
    }
}
