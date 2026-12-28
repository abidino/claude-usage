import Foundation

struct Bucket {
    var usd = 0.0, input = 0, cacheWrite = 0, cacheRead = 0, output = 0, calls = 0
    var usdInput = 0.0, usdCacheWrite = 0.0, usdCacheRead = 0.0, usdOutput = 0.0
    var tokens: Int { input + cacheWrite + cacheRead + output }
    var usdPerMTok: Double { tokens > 0 ? usd / Double(tokens) * 1_000_000 : 0 }

    mutating func add(_ r: UsageRecord) {
        usd += r.usd; input += r.input; cacheWrite += r.cacheWrite; cacheRead += r.cacheRead; output += r.output
        calls += 1
        usdInput += r.usdInput; usdCacheWrite += r.usdCacheWrite; usdCacheRead += r.usdCacheRead; usdOutput += r.usdOutput
    }
}

struct SeriesPoint: Identifiable {
    let id = UUID()
    let date: Date          // day start, or hour start for a one-day range
    let source: String
    let bucket: Bucket
}

struct ProjectRow: Identifiable {
    var id: String { project }
    let project: String
    var bucket = Bucket()
    var sources: [String: Double] = [:]
    var sessions = Set<String>()
    var lastTs = 0.0
    var mainSource: String { sources.max { $0.value < $1.value }?.key ?? "—" }
}

struct Summary {
    var from = Date(), to = Date(), days = 1, hourly = false
    var allSources: [String] = []
    var total = Bucket()
    var bySource: [(source: String, bucket: Bucket)] = []
    var byModel: [(model: String, bucket: Bucket, estimated: Bool, priced: Bool)] = []
    var projects: [ProjectRow] = []
    var series: [SeriesPoint] = []
    var slots: [Date] = []
    var today = Bucket(), lastHour = Bucket()
    var todayBySource: [(source: String, bucket: Bucket)] = []
    var lastTs = 0.0
    var oldestDay = 0
    var recordCount = 0
}

struct BudgetState {
    var monthStart = Date()
    var localMonth = 0.0           // raw sum of the transcripts this month
    var estimate = 0.0             // best guess of what the gateway counts
    var factor = 1.0               // gateway / local, measured between budget errors
    var factorMeasured = false
    var anchor: Anchor?            // the gateway's own count, the latest this month
    var sinceAnchorLocal = 0.0
    var localAtAnchor = 0.0        // what the transcripts showed when the gateway reported its count
    /// Billed by the gateway but never written to a transcript.
    var unseen: Double { max(0, estimate - localMonth) }
    var budget = 1000.0
    var threshold = 900.0
    var avgDaily = 0.0             // last 7 days, idle days count as zero, corrected by factor
    var thresholdDate: Date?
    var limitDate: Date?
    var status: Status = .good
    enum Status { case good, warning, serious, critical }
    var toThreshold: Double { max(0, threshold - estimate) }
    var toLimit: Double { max(0, budget - estimate) }
}

enum SourceOrder {
    static let fixed = Sources.order
    static func sort(_ names: [String]) -> [String] {
        names.sorted {
            let a = fixed.firstIndex(of: $0) ?? 99, b = fixed.firstIndex(of: $1) ?? 99
            return a != b ? a < b : $0 < $1
        }
    }
}

enum Summarizer {
    static let cal = Calendar.current

    static func dayInt(_ d: Date) -> Int {
        let c = cal.dateComponents([.year, .month, .day], from: d)
        return (c.year ?? 0) * 10000 + (c.month ?? 0) * 100 + (c.day ?? 0)
    }

    static func summarize(_ records: [UsageRecord], from: Date, to: Date, disabled: Set<String>, now: Date = Date()) -> Summary {
        var s = Summary()
        let fromDay = dayInt(from), toDay = dayInt(to), todayInt = dayInt(now)
        let nowMs = now.timeIntervalSince1970 * 1000
        s.from = cal.startOfDay(for: from); s.to = cal.startOfDay(for: to)
        s.days = (cal.dateComponents([.day], from: s.from, to: s.to).day ?? 0) + 1
        s.hourly = fromDay == toDay
        s.recordCount = records.count

        var sources = Set<String>()
        var bySource: [String: Bucket] = [:]
        var byModel: [String: (Bucket, Bool, Bool)] = [:]
        var projects: [String: ProjectRow] = [:]
        var cells: [Date: [String: Bucket]] = [:]
        var todayBy: [String: Bucket] = [:]

        for r in records {
            sources.insert(r.source)
            s.lastTs = max(s.lastTs, r.ts)
            if s.oldestDay == 0 || r.day < s.oldestDay { s.oldestDay = r.day }
            // "Now" ignores every filter, like the budget.
            if r.day == todayInt { s.today.add(r); todayBy[r.source, default: Bucket()].add(r) }
            if nowMs - r.ts <= 3_600_000 { s.lastHour.add(r) }
            if disabled.contains(r.source) { continue }
            guard r.day >= fromDay && r.day <= toDay else { continue }
            s.total.add(r)
            bySource[r.source, default: Bucket()].add(r)
            var m = byModel[r.model] ?? (Bucket(), r.estimated, r.priced)
            m.0.add(r); byModel[r.model] = m
            var p = projects[r.project] ?? ProjectRow(project: r.project)
            p.bucket.add(r); p.sources[r.source, default: 0] += r.usd
            if !r.session.isEmpty { p.sessions.insert(r.session) }
            p.lastTs = max(p.lastTs, r.ts)
            projects[r.project] = p
            let date = Date(timeIntervalSince1970: r.ts / 1000)
            let slot = s.hourly ? cal.dateInterval(of: .hour, for: date)!.start : cal.startOfDay(for: date)
            cells[slot, default: [:]][r.source, default: Bucket()].add(r)
        }

        s.allSources = SourceOrder.sort(Array(sources))
        s.bySource = SourceOrder.sort(Array(bySource.keys)).map { ($0, bySource[$0]!) }
        s.byModel = byModel.map { ($0.key, $0.value.0, $0.value.1, $0.value.2) }.sorted { $0.bucket.usd > $1.bucket.usd }
        s.projects = projects.values.sorted { $0.bucket.usd > $1.bucket.usd }.prefix(20).map { $0 }
        s.todayBySource = todayBy.map { ($0.key, $0.value) }.sorted { $0.bucket.usd > $1.bucket.usd }

        if s.hourly {
            s.slots = (0..<24).compactMap { cal.date(byAdding: .hour, value: $0, to: s.from) }
        } else {
            s.slots = (0..<s.days).compactMap { cal.date(byAdding: .day, value: $0, to: s.from) }
        }
        let order = s.allSources
        for slot in s.slots {
            for src in order { if let b = cells[slot]?[src] { s.series.append(SeriesPoint(date: slot, source: src, bucket: b)) } }
        }
        return s
    }

    /// What the gateway counts this month. The transcripts miss a few percent of billed calls
    /// (background requests, interrupted streams), so the estimate starts from the gateway's own number
    /// in its latest "Budget has been exceeded" answer and adds local spend after it times the measured gap.
    static func budget(_ records: [UsageRecord], anchors allAnchors: [Anchor], budget: Double, margin: Double,
                       defaultFactor: Double, useAnchors: Bool = true, now: Date = Date()) -> BudgetState {
        let anchors = useAnchors ? allAnchors : []
        var b = BudgetState()
        let comps = cal.dateComponents([.year, .month], from: now)
        b.monthStart = cal.date(from: comps) ?? cal.startOfDay(for: now)
        let startMs = b.monthStart.timeIntervalSince1970 * 1000
        let nowMs = now.timeIntervalSince1970 * 1000
        func local(_ a: Double, _ z: Double) -> Double {
            records.reduce(0) { $1.ts > a && $1.ts <= z ? $0 + $1.usd : $0 }
        }
        b.localMonth = local(startMs - 1, nowMs)

        // First error per limit level: that is when the gateway reached it.
        func firstPerLimit(_ list: [Anchor]) -> [Anchor] {
            var seen = Set<Double>()
            return list.sorted { $0.ts < $1.ts }.filter { seen.insert($0.maxBudget).inserted }
        }
        let monthAnchors = firstPerLimit(anchors.filter { $0.ts >= startMs })
        func measured(_ pair: [Anchor]) -> Double? {
            guard pair.count >= 2 else { return nil }
            let a1 = pair[pair.count - 2], a2 = pair[pair.count - 1]
            let l = local(a1.ts, a2.ts)
            return l > 1 && a2.cost > a1.cost ? min(1.5, max(1.0, (a2.cost - a1.cost) / l)) : nil
        }

        b.factor = defaultFactor
        if let f = measured(monthAnchors) {
            b.factor = f; b.factorMeasured = true
        } else {
            // No pair this month: reuse the gap measured in the latest month that had one.
            let byMonth = Dictionary(grouping: anchors.filter { $0.ts < startMs }) { a -> Int in
                let c = cal.dateComponents([.year, .month], from: Date(timeIntervalSince1970: a.ts / 1000))
                return (c.year ?? 0) * 100 + (c.month ?? 0)
            }
            for key in byMonth.keys.sorted(by: >) {
                if let f = measured(firstPerLimit(byMonth[key]!)) { b.factor = f; b.factorMeasured = true; break }
            }
            if !b.factorMeasured, let a = monthAnchors.first {
                let l = local(startMs - 1, a.ts)
                if l > 1 { b.factor = min(1.5, max(1.0, a.cost / l)); b.factorMeasured = true }
            }
        }
        if let a = monthAnchors.last {
            b.anchor = a
            b.sinceAnchorLocal = local(a.ts, nowMs)
            b.localAtAnchor = local(startMs - 1, a.ts)
            b.estimate = a.cost + b.sinceAnchorLocal * b.factor
        } else {
            b.estimate = b.localMonth * b.factor
        }

        b.budget = budget
        b.threshold = max(0, budget - margin)
        let weekAgo = cal.date(byAdding: .day, value: -6, to: cal.startOfDay(for: now))!.timeIntervalSince1970 * 1000
        b.avgDaily = local(weekAgo - 1, nowMs) * b.factor / 7
        func eta(_ target: Double) -> Date? {
            if b.estimate >= target { return now }
            guard b.avgDaily > 0 else { return nil }
            return cal.date(byAdding: .day, value: Int(ceil((target - b.estimate) / b.avgDaily)), to: now)
        }
        b.thresholdDate = eta(b.threshold)
        b.limitDate = eta(b.budget)
        if b.estimate >= b.budget { b.status = .critical }
        else if b.estimate >= b.threshold { b.status = .serious }
        else if b.estimate >= b.threshold - margin { b.status = .warning }
        return b
    }
}
