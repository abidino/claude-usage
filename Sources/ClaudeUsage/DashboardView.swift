import Charts
import SwiftUI

struct ThinBar: View {
    let value: Double
    var color: Color = Theme.accent
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.surface2)
                Capsule().fill(color).frame(width: max(0, min(1, value)) * g.size.width)
            }
        }
        .frame(height: 6)
    }
}

// MARK: - Tiles

struct Tiles: View {
    let s: Summary
    var body: some View {
        let t = s.total
        HStack(spacing: 14) {
            tile(T("Spend (local)", "Harcama (yerel)"), Fmt.usd(t.usd),
                 s.days > 1 ? T("\(Fmt.usd(t.usd / Double(s.days))) per day", "günlük ortalama \(Fmt.usd(t.usd / Double(s.days)))") : T("today", "bugün"))
            tile(T("Total tokens", "Toplam token"), Fmt.tokens(t.tokens),
                 T("cache reads \(Fmt.pct(t.tokens > 0 ? Double(t.cacheRead) / Double(t.tokens) : 0))", "cache okuma \(Fmt.pct(t.tokens > 0 ? Double(t.cacheRead) / Double(t.tokens) : 0))"))
            tile(T("Output tokens", "Çıktı token"), Fmt.tokens(t.output), T("\(Fmt.usd(t.usdOutput)) on output", "çıktıya giden \(Fmt.usd(t.usdOutput))"))
            tile(T("Average cost", "Ortalama maliyet"), Fmt.usdCents(t.usdPerMTok), T("per million tokens", "1 milyon token başına"))
            tile(T("API calls", "API çağrısı"), Fmt.count(t.calls),
                 t.calls > 0 ? T("\(Fmt.usdCents(t.usd / Double(t.calls))) per call", "çağrı başına \(Fmt.usdCents(t.usd / Double(t.calls)))") : "—")
        }
    }
    func tile(_ label: String, _ value: String, _ note: String) -> some View {
        Card(title: "") {
            VStack(alignment: .leading, spacing: 3) {
                Text(label).font(.system(size: 11)).foregroundStyle(Theme.text2)
                Text(value).font(.system(size: 22, weight: .semibold)).foregroundStyle(Theme.text)
                Text(note).font(.system(size: 10)).foregroundStyle(Theme.text2)
            }
        }
    }
}

// MARK: - Chart

struct ChartCard: View {
    @Bindable var model: AppModel
    @State private var selection: Date?
    @State private var showTable = false

    struct Seg: Identifiable { let id: String; let date: Date; let source: String; let y0: Double; let y1: Double; let top: Bool }

    var title: String {
        let s = model.summary
        switch (s.hourly, model.metric) {
        case (true, .usd): return T("Hourly spend by app", "Saatlik harcama, uygulamaya göre")
        case (true, .tokens): return T("Hourly tokens by app", "Saatlik token kullanımı, uygulamaya göre")
        case (false, .usd): return T("Daily spend by app", "Günlük harcama, uygulamaya göre")
        case (false, .tokens): return T("Daily tokens by app", "Günlük token kullanımı, uygulamaya göre")
        }
    }

    var body: some View {
        let s = model.summary
        let sources = s.allSources.filter { !model.disabled.contains($0) }
        let unit: Calendar.Component = s.hourly ? .hour : .day
        let value: (Bucket) -> Double = { model.metric == .usd ? $0.usd : Double($0.tokens) }
        let totals = Dictionary(grouping: s.series, by: \.date).mapValues { $0.reduce(0) { $0 + value($1.bucket) } }
        let maxV = totals.values.max() ?? 0
        let avg = s.slots.isEmpty ? 0 : totals.values.reduce(0, +) / Double(s.slots.count)
        let gap = maxV / 110  // about 2px between stacked segments
        let segs = segments(s, sources: sources, value: value, gap: gap)

        Card(title: title,
             subtitle: s.hourly ? Fmt.dayLong(s.from) : T("\(Fmt.day(s.from)) – \(Fmt.day(s.to)) · \(s.days) days", "\(Fmt.day(s.from)) – \(Fmt.day(s.to)) · \(s.days) gün")) {
            HStack {
                if sources.count > 1 {
                    ForEach(sources, id: \.self) { src in
                        HStack(spacing: 5) { Swatch(color: Theme.color(src)); Text(model.name(src)).font(.system(size: 11)).foregroundStyle(Theme.text2) }
                    }
                }
                Spacer()
                Button { showTable.toggle() } label: {
                    Text(showTable ? T("Chart", "Grafik") : T("Table", "Tablo")).font(.system(size: 11)).foregroundStyle(Theme.text2)
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(Theme.border))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if showTable {
                ChartTable(model: model, s: s, sources: sources, value: value)
            } else if maxV <= 0 {
                Text(T("No usage in this range", "Bu aralıkta kullanım yok")).foregroundStyle(Theme.text2).frame(maxWidth: .infinity, minHeight: 260)
            } else {
                GeometryReader { geo in
                    let barW = min(24, max(2, (geo.size.width - 140) / CGFloat(max(1, s.slots.count)) * 0.7))
                    Chart {
                        ForEach(segs) { g in
                            BarMark(x: .value("t", g.date, unit: unit), yStart: .value("a", g.y0), yEnd: .value("b", g.y1), width: .fixed(barW))
                                .foregroundStyle(Theme.color(g.source))
                                .clipShape(UnevenRoundedRectangle(topLeadingRadius: g.top ? 4 : 0, topTrailingRadius: g.top ? 4 : 0))
                        }
                        if s.slots.count > 1 && avg > 0 {
                            RuleMark(y: .value("avg", avg))
                                .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                                .foregroundStyle(Theme.text2)
                                .annotation(position: .trailing, alignment: .leading) {
                                    Text(T("Avg \(fmt(avg))", "Ort. \(fmt(avg))")).font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.text2)
                                }
                        }
                        if let sel = selection, let slot = slotFor(sel, s) {
                            RuleMark(x: .value("sel", slot, unit: unit))
                                .foregroundStyle(Theme.text.opacity(0.06))
                                .lineStyle(StrokeStyle(lineWidth: barW + 10))
                                .annotation(position: .top, spacing: 0, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                                    Tooltip(model: model, slot: slot, s: s, sources: sources)
                                }
                        }
                    }
                    .chartXSelection(value: $selection)
                    .chartYAxis {
                        AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { v in
                            AxisGridLine().foregroundStyle(Theme.grid)
                            AxisValueLabel { if let d = v.as(Double.self) { Text(fmt(d)).font(.system(size: 10)).foregroundStyle(Theme.text2) } }
                        }
                    }
                    .chartXAxis {
                        AxisMarks(values: .automatic(desiredCount: s.hourly ? 12 : 10)) { v in
                            AxisValueLabel { if let d = v.as(Date.self) { Text(s.hourly ? Fmt.hour(d) : Fmt.day(d)).font(.system(size: 10)).foregroundStyle(Theme.text2) } }
                        }
                    }
                    .chartXScale(domain: (s.slots.first ?? s.from)...(Calendar.current.date(byAdding: unit, value: 1, to: s.slots.last ?? s.to) ?? s.to))
                    .padding(.trailing, 60)
                }
                .frame(height: 280)
            }
        }
    }

    func fmt(_ v: Double) -> String { model.metric == .usd ? Fmt.usd(v) : Fmt.tokens(Int(v)) }

    func slotFor(_ d: Date, _ s: Summary) -> Date? {
        let cal = Calendar.current
        return s.slots.first { s.hourly ? cal.isDate($0, equalTo: d, toGranularity: .hour) : cal.isDate($0, inSameDayAs: d) }
    }

    func segments(_ s: Summary, sources: [String], value: (Bucket) -> Double, gap: Double) -> [Seg] {
        var out: [Seg] = []
        let byDate = Dictionary(grouping: s.series, by: \.date)
        for slot in s.slots {
            let pts = sources.compactMap { src in byDate[slot]?.first { $0.source == src } }.filter { value($0.bucket) > 0 }
            var acc = 0.0
            for (i, p) in pts.enumerated() {
                let v = value(p.bucket)
                let y0 = acc + (i > 0 ? gap : 0)
                acc += v
                if acc - y0 > 0 { out.append(Seg(id: "\(slot.timeIntervalSince1970)-\(p.source)", date: slot, source: p.source, y0: y0, y1: acc, top: i == pts.count - 1)) }
            }
        }
        return out
    }
}

struct Tooltip: View {
    let model: AppModel
    let slot: Date
    let s: Summary
    let sources: [String]
    var body: some View {
        let pts = s.series.filter { $0.date == slot && sources.contains($0.source) }
        let usd = pts.reduce(0) { $0 + $1.bucket.usd }
        let tok = pts.reduce(0) { $0 + $1.bucket.tokens }
        VStack(alignment: .leading, spacing: 4) {
            Text(s.hourly ? "\(Fmt.dayLong(slot)) · \(Fmt.time(slot))" : Fmt.dayLong(slot)).font(.system(size: 11, weight: .semibold))
            ForEach(pts) { p in
                HStack(spacing: 6) {
                    Swatch(color: Theme.color(p.source))
                    Text(model.name(p.source)).foregroundStyle(Theme.text2).lineLimit(1)
                    Spacer(minLength: 12)
                    Text(Fmt.usd(p.bucket.usd)).monospacedDigit()
                    Text(Fmt.tokens(p.bucket.tokens)).foregroundStyle(Theme.text2).monospacedDigit().frame(width: 56, alignment: .trailing)
                }
            }
            if pts.isEmpty { Text(T("No usage", "Kullanım yok")).foregroundStyle(Theme.text2) }
            Divider()
            HStack { Text(T("Total", "Toplam")).fontWeight(.semibold); Spacer(); Text(Fmt.usd(usd)).fontWeight(.semibold); Text(Fmt.tokens(tok)).foregroundStyle(Theme.text2).frame(width: 56, alignment: .trailing) }
        }
        .font(.system(size: 11))
        .foregroundStyle(Theme.text)
        .padding(10)
        .frame(width: 250)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.border))
        .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
    }
}

struct ChartTable: View {
    let model: AppModel
    let s: Summary
    let sources: [String]
    let value: (Bucket) -> Double
    var body: some View {
        let byDate = Dictionary(grouping: s.series, by: \.date)
        ScrollView {
            Grid(alignment: .trailing, horizontalSpacing: 16, verticalSpacing: 6) {
                GridRow {
                    Text(s.hourly ? T("Hour", "Saat") : T("Day", "Gün")).gridColumnAlignment(.leading)
                    ForEach(sources, id: \.self) { Text(model.name($0)) }
                    Text(T("Total", "Toplam"))
                }
                .font(.system(size: 11)).foregroundStyle(Theme.text2)
                ForEach(s.slots.reversed(), id: \.self) { slot in
                    let pts = byDate[slot] ?? []
                    GridRow {
                        Text(s.hourly ? Fmt.time(slot) : Fmt.day(slot))
                        ForEach(sources, id: \.self) { src in Text(f(pts.first { $0.source == src }.map { value($0.bucket) } ?? 0)) }
                        Text(f(pts.filter { sources.contains($0.source) }.reduce(0) { $0 + value($1.bucket) })).fontWeight(.semibold)
                    }
                    .font(.system(size: 12).monospacedDigit()).foregroundStyle(Theme.text)
                }
            }
        }
        .frame(height: 280)
    }
    func f(_ v: Double) -> String { model.metric == .usd ? Fmt.usd(v) : Fmt.tokens(Int(v)) }
}

// MARK: - Tables

struct AppsCard: View {
    let model: AppModel
    let s: Summary
    var body: some View {
        Card(title: T("By app", "Uygulamalara göre"), subtitle: T("Tokens and dollars each app burned", "Hangi uygulama ne kadar token ve dolar yaktı")) {
            let parts = s.bySource.filter { $0.bucket.usd > 0 }
            if parts.isEmpty { Text(T("No usage in this range.", "Bu aralıkta kullanım yok.")).foregroundStyle(Theme.text2) }
            GeometryReader { g in
                HStack(spacing: 2) {
                    ForEach(parts, id: \.source) { p in
                        let share = s.total.usd > 0 ? p.bucket.usd / s.total.usd : 0
                        let w = max(0, g.size.width - CGFloat(parts.count - 1) * 2) * share
                        RoundedRectangle(cornerRadius: 4).fill(Theme.color(p.source)).frame(width: w)
                            .overlay(alignment: .leading) {
                                if w > 44 {
                                    Text(Fmt.pct(share)).font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(Theme.darkInk(p.source) ? Color(white: 0.04) : .white).padding(.leading, 8)
                                }
                            }
                            .help("\(model.name(p.source)): \(Fmt.usd(p.bucket.usd))")
                    }
                }
            }
            .frame(height: 28)
            Grid(alignment: .trailing, horizontalSpacing: 14, verticalSpacing: 8) {
                GridRow {
                    Text(T("App", "Uygulama")).gridColumnAlignment(.leading)
                    Text(T("Spend", "Harcama")); Text(T("Share", "Pay")); Text(T("Tokens", "Token")); Text(T("Output", "Çıktı"))
                    Text(T("Calls", "Çağrı")); Text(T("$ / 1M tokens", "$ / 1M token"))
                }
                .font(.system(size: 11)).foregroundStyle(Theme.text2)
                ForEach(s.bySource, id: \.source) { r in
                    GridRow {
                        HStack(spacing: 6) { Swatch(color: Theme.color(r.source)); Text(model.name(r.source)).lineLimit(1) }
                        Text(Fmt.usd(r.bucket.usd)).fontWeight(.semibold)
                        Text(Fmt.pct(s.total.usd > 0 ? r.bucket.usd / s.total.usd : 0))
                        Text(Fmt.tokens(r.bucket.tokens)); Text(Fmt.tokens(r.bucket.output))
                        Text(Fmt.count(r.bucket.calls)); Text(Fmt.usdCents(r.bucket.usdPerMTok))
                    }
                    .font(.system(size: 12).monospacedDigit()).foregroundStyle(Theme.text)
                }
            }
        }
    }
}

struct TypesCard: View {
    let s: Summary
    var body: some View {
        let t = s.total
        let rows: [(String, String, Int, Double)] = [
            (T("Input", "Girdi"), T("new, uncached input", "cache dışı yeni girdi"), t.input, t.usdInput),
            (T("Cache write", "Cache yazma"), T("context written to the cache", "bağlamın cache'e yazılması"), t.cacheWrite, t.usdCacheWrite),
            (T("Cache read", "Cache okuma"), T("context read from the cache", "cache'ten okunan bağlam"), t.cacheRead, t.usdCacheRead),
            (T("Output", "Çıktı"), T("what the model wrote (incl. web search)", "modelin yazdığı (web araması dahil)"), t.output, t.usdOutput),
        ]
        let maxUsd = rows.map(\.3).max() ?? 0
        Card(title: T("By token type", "Token türlerine göre"), subtitle: T("Where the money went", "Paranın hangi token türüne gittiği")) {
            Grid(alignment: .trailing, horizontalSpacing: 14, verticalSpacing: 10) {
                GridRow {
                    Text(T("Type", "Tür")).gridColumnAlignment(.leading); Text(T("Tokens", "Token")); Text(T("Token share", "Token payı"))
                    Text(T("Spend", "Harcama")); Text(T("Share of spend", "Paranın payı")).gridColumnAlignment(.leading)
                }
                .font(.system(size: 11)).foregroundStyle(Theme.text2)
                ForEach(rows, id: \.0) { r in
                    GridRow {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(r.0).font(.system(size: 12))
                            Text(r.1).font(.system(size: 10)).foregroundStyle(Theme.text2)
                        }
                        Text(Fmt.tokens(r.2))
                        Text(Fmt.pct(t.tokens > 0 ? Double(r.2) / Double(t.tokens) : 0))
                        Text(Fmt.usd(r.3)).fontWeight(.semibold)
                        HStack(spacing: 8) {
                            ThinBar(value: maxUsd > 0 ? r.3 / maxUsd : 0).frame(minWidth: 80)
                            Text(Fmt.pct(t.usd > 0 ? r.3 / t.usd : 0)).frame(width: 40, alignment: .trailing)
                        }
                    }
                    .font(.system(size: 12).monospacedDigit()).foregroundStyle(Theme.text)
                }
            }
        }
    }
}

struct ProjectsCard: View {
    let model: AppModel
    let s: Summary
    var body: some View {
        Card(title: T("Projects", "Projeler ve ticket'lar"), subtitle: T("The 20 most expensive working folders in this range", "Aralıktaki en pahalı 20 çalışma klasörü")) {
            if s.projects.isEmpty { Text(T("No usage in this range.", "Bu aralıkta kullanım yok.")).foregroundStyle(Theme.text2) }
            Grid(alignment: .trailing, horizontalSpacing: 12, verticalSpacing: 7) {
                GridRow {
                    Text(T("Folder", "Klasör")).gridColumnAlignment(.leading); Text(T("App", "Uygulama")).gridColumnAlignment(.leading)
                    Text(T("Sessions", "Oturum")); Text(T("Tokens", "Token")); Text(T("Spend", "Harcama")); Text(T("Last", "Son"))
                }
                .font(.system(size: 11)).foregroundStyle(Theme.text2)
                ForEach(s.projects) { p in
                    GridRow {
                        Text(p.project).lineLimit(1).truncationMode(.middle).frame(maxWidth: 300, alignment: .leading).help(p.project)
                        HStack(spacing: 6) {
                            Swatch(color: Theme.color(p.mainSource))
                            Text(model.name(p.mainSource) + (p.sources.count > 1 ? " +\(p.sources.count - 1)" : "")).lineLimit(1)
                        }
                        Text(Fmt.count(p.sessions.count)); Text(Fmt.tokens(p.bucket.tokens))
                        Text(Fmt.usd(p.bucket.usd)).fontWeight(.semibold)
                        Text(Fmt.ago(p.lastTs)).foregroundStyle(Theme.text2)
                    }
                    .font(.system(size: 12).monospacedDigit()).foregroundStyle(Theme.text)
                }
            }
        }
    }
}

struct ModelsCard: View {
    let s: Summary
    var body: some View {
        Card(title: T("By model", "Modellere göre"), subtitle: T("At current list prices", "Güncel liste fiyatıyla")) {
            Grid(alignment: .trailing, horizontalSpacing: 14, verticalSpacing: 7) {
                GridRow {
                    Text(T("Model", "Model")).gridColumnAlignment(.leading); Text(T("Calls", "Çağrı")); Text(T("Tokens", "Token"))
                    Text(T("$ / 1M tokens", "$ / 1M token")); Text(T("Spend", "Harcama"))
                }
                .font(.system(size: 11)).foregroundStyle(Theme.text2)
                ForEach(s.byModel, id: \.model) { m in
                    GridRow {
                        Text(m.model + (m.estimated ? " ≈" : "") + (m.priced ? "" : T(" (unpriced)", " (fiyatsız)"))).lineLimit(1)
                        Text(Fmt.count(m.bucket.calls)); Text(Fmt.tokens(m.bucket.tokens))
                        Text(Fmt.usdCents(m.bucket.usdPerMTok)); Text(Fmt.usd(m.bucket.usd)).fontWeight(.semibold)
                    }
                    .font(.system(size: 12).monospacedDigit()).foregroundStyle(Theme.text)
                }
            }
        }
    }
}

struct Footer: View {
    let s: Summary
    let demo: Bool
    let priceText: String
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(T("Amounts in the tiles, chart and tables come from local Claude Code transcripts. ", "Kutu, grafik ve tablolardaki tutarlar yerel Claude Code kayıtlarından. ") + priceText)
            Text(demo ? T("Demo data: made-up usage, nothing was read from disk.", "Demo verisi: uydurma kullanım, diskten bir şey okunmadı.")
                 : T("Source: ~/.claude/projects · \(Fmt.count(s.recordCount)) API calls · Claude Code deletes transcripts older than 30 days; this app keeps every call it saw in its own ledger.",
                     "Kaynak: ~/.claude/projects · \(Fmt.count(s.recordCount)) API çağrısı · Claude Code 30 günden eski kayıtları siler, bu uygulama her çağrıyı kendi defterinde saklar."))
            Text(T("Not affiliated with Anthropic.", "Anthropic ile bağlantılı değildir."))
        }
        .font(.system(size: 10)).foregroundStyle(Theme.text2)
    }
}
