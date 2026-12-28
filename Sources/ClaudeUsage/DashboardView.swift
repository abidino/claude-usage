import Charts
import SwiftUI

struct DashboardView: View {
    @Bindable var model: AppModel
    @State private var showSettings = false

    var body: some View {
        ScrollView {
            DashboardContent(model: model, showSettings: $showSettings)
                .padding(20)
                .frame(maxWidth: 1480)
                .frame(maxWidth: .infinity)
        }
        .background(Theme.page)
        .sheet(isPresented: $showSettings) { SettingsView(model: model) }
        .onAppear { model.refresh() }
        .id(model.language)
    }
}

struct DashboardContent: View {
    @Bindable var model: AppModel
    @Binding var showSettings: Bool

    var body: some View {
        let s = model.summary
        VStack(alignment: .leading, spacing: 14) {
            HeaderBar(model: model, showSettings: $showSettings)
            FilterBar(model: model)
            HStack(alignment: .top, spacing: 14) {
                BudgetCard(b: model.budgetState).frame(maxWidth: .infinity)
                LiveCard(model: model, s: s).frame(width: 460)
            }
            .fixedSize(horizontal: false, vertical: true)
            Tiles(s: s)
            ChartCard(model: model)
            HStack(alignment: .top, spacing: 14) {
                AppsCard(model: model, s: s)
                TypesCard(s: s)
            }
            .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .top, spacing: 14) {
                ProjectsCard(model: model, s: s)
                ModelsCard(s: s)
            }
            .fixedSize(horizontal: false, vertical: true)
            Footer(s: s, demo: model.demo)
        }
    }
}

// MARK: - Header & filters

struct HeaderBar: View {
    @Bindable var model: AppModel
    @Binding var showSettings: Bool
    var body: some View {
        HStack(spacing: 10) {
            Text("Claude Usage").font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.text)
            if model.demo {
                Text(T("DEMO DATA", "DEMO VERİSİ")).font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.text2)
                    .padding(.horizontal, 6).padding(.vertical, 2).overlay(Capsule().strokeBorder(Theme.border))
            }
            Spacer()
            HStack(spacing: 6) {
                Circle().fill(model.scanning ? Theme.warning : Theme.good).frame(width: 7, height: 7)
                Text(model.scanning ? T("Reading…", "Okunuyor…")
                     : model.lastScan.map { T("Updated \(Fmt.time($0)) · every 15 min", "Güncellendi \(Fmt.time($0)) · 15 dk'da bir") } ?? "—")
                    .font(.system(size: 11)).foregroundStyle(Theme.text2)
            }
            IconButton(symbol: "arrow.clockwise", help: T("Refresh now", "Şimdi yenile")) { model.refresh() }
            IconButton(symbol: "gearshape", help: T("Settings", "Ayarlar")) { showSettings = true }
        }
    }
}

struct IconButton: View {
    let symbol: String
    let help: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.text2)
                .frame(width: 28, height: 28)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.border))
        }
        .buttonStyle(.plain).help(help)
    }
}

struct Segmented<T: Hashable & Identifiable>: View {
    let items: [T]
    let title: (T) -> String
    @Binding var selection: T
    var body: some View {
        HStack(spacing: 2) {
            ForEach(items) { item in
                let on = item == selection
                Button { selection = item } label: {
                    Text(title(item)).font(.system(size: 12, weight: on ? .semibold : .regular))
                        .foregroundStyle(on ? Theme.text : Theme.text2)
                        .padding(.horizontal, 11).padding(.vertical, 5)
                        .background(on ? Theme.surface : .clear, in: RoundedRectangle(cornerRadius: 7))
                        .shadow(color: on ? .black.opacity(0.12) : .clear, radius: 1, y: 1)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Theme.surface2, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.border))
    }
}

struct FilterBar: View {
    @Bindable var model: AppModel
    var body: some View {
        HStack(spacing: 12) {
            Segmented(items: RangeChoice.allCases, title: \.title, selection: $model.range)
            if model.range == .custom {
                DatePicker("", selection: $model.customFrom, displayedComponents: .date).labelsHidden().frame(width: 110)
                Text("–").foregroundStyle(Theme.text2)
                DatePicker("", selection: $model.customTo, displayedComponents: .date).labelsHidden().frame(width: 110)
            }
            Spacer(minLength: 8)
            ForEach(model.summary.allSources, id: \.self) { src in
                let on = !model.disabled.contains(src)
                Button { model.toggle(src) } label: {
                    HStack(spacing: 6) {
                        Swatch(color: Theme.color(src)).opacity(on ? 1 : 0.35)
                        Text(model.name(src)).font(.system(size: 12)).foregroundStyle(on ? Theme.text : Theme.text2)
                    }
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(on ? Theme.surface : .clear, in: Capsule())
                    .overlay(Capsule().strokeBorder(Theme.border))
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            Segmented(items: Metric.allCases, title: \.title, selection: $model.metric)
        }
    }
}

// MARK: - Budget

struct BudgetCard: View {
    let b: BudgetState
    var status: (String, String, Color) {
        switch b.status {
        case .good: (T("On track", "Yolunda"), "checkmark.circle.fill", Theme.good)
        case .warning: (T("Nearing threshold", "Eşiğe yaklaşıyor"), "exclamationmark.triangle.fill", Theme.warning)
        case .serious: (T("Request threshold passed", "Talep eşiği aşıldı"), "exclamationmark.circle.fill", Theme.serious)
        case .critical: (T("Limit exceeded", "Limit aşıldı"), "xmark.circle.fill", Theme.critical)
        }
    }
    var fill: Color {
        switch b.status { case .good: Theme.accent; case .warning: Theme.warning; case .serious: Theme.serious; case .critical: Theme.critical }
    }

    var body: some View {
        Card(title: T("\(Fmt.month(b.monthStart)) budget", "\(Fmt.month(b.monthStart)) bütçesi"),
             subtitle: T("Resets on the 1st", "Ay başında sıfırlanır")
                + (b.factorMeasured ? T(" · estimated as your gateway counts it", " · gateway'in saydığına göre tahmin") : "")) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(Fmt.usd(b.estimate)).font(.system(size: 48, weight: .semibold)).foregroundStyle(Theme.text)
                Text("/ \(Fmt.usd(b.budget)) · \(Fmt.pct(b.budget > 0 ? b.estimate / b.budget : 0))")
                    .font(.system(size: 18)).foregroundStyle(Theme.text2)
                Spacer()
                Label { Text(status.0).foregroundStyle(Theme.text) } icon: { Image(systemName: status.1).foregroundStyle(status.2) }
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .overlay(Capsule().strokeBorder(Theme.border))
            }
            Meter(b: b, fill: fill).frame(height: 44)
            Text(explanation).font(.system(size: 11)).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
            Divider().overlay(Theme.grid)
            HStack(alignment: .top) {
                Fact(k: T("Left to request threshold", "Talep eşiğine kalan"),
                     v: b.toThreshold > 0 ? Fmt.usd(b.toThreshold) : T("Passed", "Aşıldı"),
                     s: T("threshold \(Fmt.usd(b.threshold)) · \(Fmt.usd(b.toLimit)) left to limit",
                          "eşik \(Fmt.usd(b.threshold)) · limite kalan \(Fmt.usd(b.toLimit))"))
                Fact(k: T("Daily pace (last 7 days)", "Günlük hız (son 7 gün)"), v: Fmt.usd(b.avgDaily), s: limitLine)
                Fact(k: T("Threshold date", "Talep eşiği tarihi"), v: thresholdValue, s: thresholdSub)
            }
        }
    }

    var explanation: String {
        let f = Fmt.factor(b.factor)
        if let a = b.anchor {
            let when = Date(timeIntervalSince1970: a.ts / 1000)
            return T("Your gateway reported \(Fmt.usd(a.cost)) on \(Fmt.day(when)) \(Fmt.time(when)) (limit then \(Fmt.usd(a.maxBudget))). "
                     + "Since then local transcripts show \(Fmt.usd(b.sinceAnchorLocal)) × \(f) (measured gap). Raw local total \(Fmt.usd(b.localMonth)).",
                     "Gateway \(Fmt.day(when)) \(Fmt.time(when))'te \(Fmt.usd(a.cost)) dedi (o anki limit \(Fmt.usd(a.maxBudget))). "
                     + "Sonrası yerel kayıtlarda \(Fmt.usd(b.sinceAnchorLocal)) × \(f) (ölçülen fark). Yerel kayıtların ham toplamı \(Fmt.usd(b.localMonth)).")
        }
        if b.factorMeasured {
            return T("Local transcripts \(Fmt.usd(b.localMonth)) × \(f), the gap measured last time your gateway reported its count.",
                     "Yerel kayıtlar \(Fmt.usd(b.localMonth)) × \(f); gateway'in son bildirdiği sayımla ölçülen fark.")
        }
        return T("Sum of local Claude Code transcripts at API list prices.",
                 "Yerel Claude Code kayıtlarının liste fiyatıyla toplamı.")
    }
    var limitLine: String {
        guard let d = b.limitDate else { return "" }
        return b.estimate >= b.budget ? T("limit reached", "limit doldu") : T("limit around \(Fmt.day(d))", "limit tahmini \(Fmt.day(d))")
    }
    var thresholdValue: String {
        guard let d = b.thresholdDate else { return "—" }
        return b.estimate >= b.threshold ? T("Reached", "Ulaşıldı") : Fmt.day(d)
    }
    var thresholdSub: String {
        guard let d = b.thresholdDate else { return T("no spend in the last 7 days", "son 7 günde harcama yok") }
        if b.estimate >= b.threshold { return T("time to ask for more", "talep zamanı geldi") }
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()), to: Calendar.current.startOfDay(for: d)).day ?? 0
        return T("in \(days) days at this pace", "bu hızla \(days) gün sonra")
    }
}

struct Meter: View {
    let b: BudgetState
    let fill: Color
    var body: some View {
        GeometryReader { geo in
            let maxV = max(b.budget, b.estimate, 1)
            let w = geo.size.width
            let barY: CGFloat = 18
            ZStack(alignment: .topLeading) {
                Capsule().fill(Theme.accentTrack).frame(height: 10).offset(y: barY)
                Capsule().fill(fill).frame(width: max(0, min(1, b.estimate / maxV)) * w, height: 10).offset(y: barY)
                tick(x: b.threshold / maxV * w, label: T("Request threshold \(Fmt.usd(b.threshold))", "Talep eşiği \(Fmt.usd(b.threshold))"), above: true, w: w)
                if b.estimate > b.budget { tick(x: b.budget / maxV * w, label: T("Limit \(Fmt.usd(b.budget))", "Limit \(Fmt.usd(b.budget))"), above: false, w: w) }
            }
        }
    }
    @ViewBuilder func tick(x: CGFloat, label: String, above: Bool, w: CGFloat) -> some View {
        let rightSide = x > w * 0.7
        Path { p in p.move(to: CGPoint(x: x, y: above ? 4 : 14)); p.addLine(to: CGPoint(x: x, y: above ? 32 : 42)) }
            .stroke(Theme.text2, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
        Text(label).font(.system(size: 10)).foregroundStyle(Theme.text2).fixedSize()
            .frame(width: 180, alignment: rightSide ? .trailing : .leading)
            .offset(x: rightSide ? x - 186 : x + 6, y: above ? 0 : 31)
    }
}

struct Fact: View {
    let k: String, v: String, s: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(k).font(.system(size: 11)).foregroundStyle(Theme.text2)
            Text(v).font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.text)
            Text(s).font(.system(size: 10)).foregroundStyle(Theme.text2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Live

struct LiveCard: View {
    let model: AppModel
    let s: Summary
    var body: some View {
        Card(title: T("Now", "Anlık"),
             subtitle: s.lastTs > 0 ? T("Last call \(Fmt.ago(s.lastTs)) · \(Fmt.time(Date(timeIntervalSince1970: s.lastTs / 1000)))",
                                       "Son kayıt \(Fmt.ago(s.lastTs)) · \(Fmt.time(Date(timeIntervalSince1970: s.lastTs / 1000)))")
                                  : T("No calls yet", "Kayıt yok")) {
            HStack(alignment: .top) {
                big(T("Today", "Bugün"), s.today)
                big(T("Last hour", "Son 1 saat"), s.lastHour)
            }
            Spacer(minLength: 4)
            let top = s.todayBySource.first?.bucket.usd ?? 0
            if s.todayBySource.isEmpty {
                Text(T("No usage today yet.", "Bugün henüz kullanım yok.")).font(.system(size: 11)).foregroundStyle(Theme.text2)
            }
            ForEach(s.todayBySource, id: \.source) { row in
                HStack(spacing: 8) {
                    Swatch(color: Theme.color(row.source))
                    Text(model.name(row.source)).font(.system(size: 12)).foregroundStyle(Theme.text).lineLimit(1).frame(width: 170, alignment: .leading)
                    ThinBar(value: top > 0 ? row.bucket.usd / top : 0, color: Theme.color(row.source))
                    Text(Fmt.usd(row.bucket.usd)).font(.system(size: 12).monospacedDigit()).foregroundStyle(Theme.text).frame(width: 70, alignment: .trailing)
                }
            }
        }
    }
    func big(_ title: String, _ b: Bucket) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 11)).foregroundStyle(Theme.text2)
            Text(Fmt.usd(b.usd)).font(.system(size: 28, weight: .semibold)).foregroundStyle(Theme.text)
            Text(T("\(Fmt.tokens(b.tokens)) tokens · \(Fmt.count(b.calls)) calls", "\(Fmt.tokens(b.tokens)) token · \(Fmt.count(b.calls)) çağrı"))
                .font(.system(size: 11)).foregroundStyle(Theme.text2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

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
        Card(title: T("By model", "Modellere göre"), subtitle: T("At API list prices", "Liste fiyatıyla hesaplandı")) {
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
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(T("Amounts in the tiles, chart and tables come from local Claude Code transcripts at API list prices (\(Pricing.source), \(Pricing.date)).",
                   "Kutu, grafik ve tablolardaki tutarlar yerel Claude Code kayıtlarından, liste fiyatıyla (\(Pricing.source), \(Pricing.date))."))
            Text(demo ? T("Demo data: made-up usage, nothing was read from disk.", "Demo verisi: uydurma kullanım, diskten bir şey okunmadı.")
                 : T("Source: ~/.claude/projects · \(Fmt.count(s.recordCount)) API calls · Claude Code deletes transcripts older than 30 days; this app keeps every call it saw in its own ledger.",
                     "Kaynak: ~/.claude/projects · \(Fmt.count(s.recordCount)) API çağrısı · Claude Code 30 günden eski kayıtları siler, bu uygulama her çağrıyı kendi defterinde saklar."))
            Text(T("Not affiliated with Anthropic.", "Anthropic ile bağlantılı değildir."))
        }
        .font(.system(size: 10)).foregroundStyle(Theme.text2)
    }
}
