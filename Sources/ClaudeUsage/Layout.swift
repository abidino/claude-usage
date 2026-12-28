import AppKit
import SwiftUI

/// Two parts that never mix: the month on the left (budget and right now, no filter touches it)
/// and the analysis on the right, where the range, app and metric filters apply.
struct DashboardView: View {
    @Bindable var model: AppModel
    @State private var showSettings = false

    var body: some View {
        HStack(spacing: 0) {
            ScrollView { MonthPane(model: model, showSettings: $showSettings).padding(16) }
                .frame(width: MonthPane.width)
                .background(Theme.pane)
            Rectangle().fill(Theme.border).frame(width: 1)
            ScrollView { AnalysisPane(model: model).padding(20) }
                .background(Theme.page)
        }
        .sheet(isPresented: $showSettings) { SettingsView(model: model) }
        .onAppear { model.refresh() }
        .id(model.language)
    }
}

/// The same layout without scroll views, at its full height, for `--snapshot`.
struct DashboardPrint: View {
    let model: AppModel
    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            MonthPane(model: model, showSettings: .constant(false)).padding(16)
                .frame(width: MonthPane.width).frame(maxHeight: .infinity, alignment: .top).background(Theme.pane)
            Rectangle().fill(Theme.border).frame(width: 1)
            AnalysisPane(model: model).padding(20).background(Theme.page)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Month pane (filter independent)

struct MonthPane: View {
    static let width: CGFloat = 340
    @Bindable var model: AppModel
    @Binding var showSettings: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                AppMark()
                VStack(alignment: .leading, spacing: 1) {
                    Text("Claude Usage").font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.text)
                    Text(updatedText).font(.system(size: 10)).foregroundStyle(Theme.text2)
                }
                Spacer()
                Button { model.refresh() } label: { Image(systemName: "arrow.clockwise") }
                    .buttonStyle(.borderless).help(T("Refresh now", "Şimdi yenile")).disabled(model.scanning)
                Button { showSettings = true } label: { Image(systemName: "gearshape") }
                    .buttonStyle(.borderless).help(T("Settings", "Ayarlar"))
            }
            .padding(.top, 18)   // clear the window's traffic lights
            if model.demo {
                Text(T("Demo data", "Demo verisi")).font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.text2)
                    .padding(.horizontal, 7).padding(.vertical, 2).overlay(Capsule().strokeBorder(Theme.border))
            }
            HStack(spacing: 6) {
                Text(T("THIS MONTH", "BU AY")).font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.text2)
                Text(T("· not affected by filters", "· filtrelerden bağımsız")).font(.system(size: 10)).foregroundStyle(Theme.text2)
            }
            .padding(.top, 4)
            BudgetPanel(model: model)
            NowCard(model: model)
        }
    }

    var updatedText: String {
        if model.scanning { return T("Reading…", "Okunuyor…") }
        return model.lastScan.map { T("Updated \(Fmt.time($0)) · every 15 min", "Güncellendi \(Fmt.time($0)) · 15 dk'da bir") } ?? "—"
    }
}

struct AppMark: View {
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: 7).fill(LinearGradient(colors: [Theme.series[0], Color(light: 0x1757ac, dark: 0x1b64be)], startPoint: .top, endPoint: .bottom))
            HStack(alignment: .bottom, spacing: 2) {
                ForEach([0.35, 0.55, 0.8], id: \.self) { h in
                    RoundedRectangle(cornerRadius: 1).fill(.white.opacity(h == 0.8 ? 1 : 0.6)).frame(width: 4, height: 18 * h)
                }
            }
            .padding(6)
        }
        .frame(width: 28, height: 28)
    }
}

struct BudgetPanel: View {
    @Bindable var model: AppModel
    @State private var editing = false

    var b: BudgetState { model.budgetState }
    var status: (String, String, Color) {
        switch b.status {
        case .good: (T("On track", "Yolunda"), "checkmark.circle.fill", Theme.good)
        case .warning: (T("Nearing threshold", "Eşiğe yaklaşıyor"), "exclamationmark.triangle.fill", Theme.warning)
        case .serious: (T("Threshold passed", "Talep eşiği aşıldı"), "exclamationmark.circle.fill", Theme.serious)
        case .critical: (T("Limit exceeded", "Limit aşıldı"), "xmark.circle.fill", Theme.critical)
        }
    }
    var fill: Color {
        switch b.status { case .good: Theme.accent; case .warning: Theme.warning; case .serious: Theme.serious; case .critical: Theme.critical }
    }

    var body: some View {
        Card(title: T("\(Fmt.month(b.monthStart)) budget", "\(Fmt.month(b.monthStart)) bütçesi"),
             subtitle: T("Resets on the 1st", "Ay başında sıfırlanır")) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Fmt.usd(b.estimate)).font(.system(size: 36, weight: .semibold)).foregroundStyle(Theme.text)
                    .minimumScaleFactor(0.6).lineLimit(1)
                if model.budgetSet {
                    Text("/ \(Fmt.usd(b.budget))").font(.system(size: 15)).foregroundStyle(Theme.text2)
                }
                Spacer(minLength: 0)
                Button { editing = true } label: { Image(systemName: "pencil") }
                    .buttonStyle(.borderless).help(T("Set monthly limit", "Aylık limiti ayarla"))
                    .popover(isPresented: $editing, arrowEdge: .trailing) { LimitEditor(model: model) }
            }
            if model.budgetSet {
                Label { Text(status.0).foregroundStyle(Theme.text) } icon: { Image(systemName: status.1).foregroundStyle(status.2) }
                    .font(.system(size: 11, weight: .semibold))
                MiniMeter(b: b, fill: fill)
                VStack(alignment: .leading, spacing: 10) {
                    Row(k: T("Left to request threshold", "Talep eşiğine kalan"),
                        v: b.toThreshold > 0 ? Fmt.usd(b.toThreshold) : T("Passed", "Aşıldı"),
                        s: T("threshold \(Fmt.usd(b.threshold)) · \(Fmt.usd(b.toLimit)) to limit", "eşik \(Fmt.usd(b.threshold)) · limite \(Fmt.usd(b.toLimit))"))
                    Row(k: T("Daily pace, last 7 days", "Günlük hız, son 7 gün"), v: Fmt.usd(b.avgDaily), s: limitLine)
                    Row(k: T("Threshold date", "Talep eşiği tarihi"), v: thresholdValue, s: thresholdSub)
                }
                .padding(.top, 2)
            } else {
                Text(T("Enter your monthly limit to see how much is left and when you will reach it.",
                       "Ne kadar kaldığını ve ne zaman dolacağını görmek için aylık limitini gir."))
                    .font(.system(size: 11)).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
                Button(T("Set monthly limit", "Aylık limiti gir")) { editing = true }.controlSize(.regular)
            }
            Divider().overlay(Theme.grid)
            Text(explanation).font(.system(size: 10)).foregroundStyle(Theme.text2).fixedSize(horizontal: false, vertical: true)
        }
    }

    var explanation: String {
        let f = Fmt.factor(b.factor)
        if let a = b.anchor {
            let when = Date(timeIntervalSince1970: a.ts / 1000)
            return T("Your gateway reported \(Fmt.usd(a.cost)) on \(Fmt.day(when)) \(Fmt.time(when)) (limit then \(Fmt.usd(a.maxBudget))). Since then: \(Fmt.usd(b.sinceAnchorLocal)) in transcripts × \(f) measured gap. Raw local total \(Fmt.usd(b.localMonth)).",
                     "Gateway \(Fmt.day(when)) \(Fmt.time(when))'te \(Fmt.usd(a.cost)) dedi (o anki limit \(Fmt.usd(a.maxBudget))). Sonrası: kayıtlarda \(Fmt.usd(b.sinceAnchorLocal)) × \(f) ölçülen fark. Yerel ham toplam \(Fmt.usd(b.localMonth)).")
        }
        if b.factorMeasured {
            return T("Transcripts \(Fmt.usd(b.localMonth)) × \(f), the gap measured the last time your gateway reported its count.",
                     "Kayıtlar \(Fmt.usd(b.localMonth)) × \(f); gateway'in son bildirdiği sayımla ölçülen fark.")
        }
        return T("Sum of this month's Claude Code transcripts, all apps.", "Bu ayın tüm uygulamalardaki Claude Code kayıtlarının toplamı.")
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
        if days <= 1 { return T("tomorrow at this pace", "bu hızla yarın") }
        return T("in \(days) days at this pace", "bu hızla \(days) gün sonra")
    }
}

struct Row: View {
    let k: String, v: String, s: String
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 1) {
                Text(k).font(.system(size: 11)).foregroundStyle(Theme.text2)
                if !s.isEmpty { Text(s).font(.system(size: 10)).foregroundStyle(Theme.text2) }
            }
            Spacer(minLength: 8)
            Text(v).font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.text)
        }
    }
}

struct MiniMeter: View {
    let b: BudgetState
    let fill: Color
    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { g in
                let maxV = max(b.budget, b.estimate, 1)
                let w = g.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.accentTrack)
                    Capsule().fill(fill).frame(width: max(0, min(1, b.estimate / maxV)) * w)
                    Rectangle().fill(Theme.text).frame(width: 2, height: 14).offset(x: b.threshold / maxV * w - 1)
                    if b.estimate > b.budget { Rectangle().fill(Theme.text2).frame(width: 2, height: 14).offset(x: b.budget / maxV * w - 1) }
                }
            }
            .frame(height: 8)
            HStack {
                Text(Fmt.pct(b.budget > 0 ? b.estimate / b.budget : 0)).font(.system(size: 10, weight: .semibold))
                Spacer()
                Text(T("▎threshold \(Fmt.usd(b.threshold))", "▎eşik \(Fmt.usd(b.threshold))")).font(.system(size: 10))
            }
            .foregroundStyle(Theme.text2)
        }
    }
}

struct LimitEditor: View {
    @Bindable var model: AppModel
    @State private var limit: Double = 0
    @State private var margin: Double = 100
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(T("Monthly limit", "Aylık limit")).font(.system(size: 13, weight: .semibold))
            LabeledContent(T("Limit (USD)", "Limit (USD)")) {
                TextField("", value: $limit, format: .number).textFieldStyle(.roundedBorder).frame(width: 110)
            }
            LabeledContent(T("Warn me this much below", "Bu kadar altında uyar")) {
                TextField("", value: $margin, format: .number).textFieldStyle(.roundedBorder).frame(width: 110)
            }
            Text(T("Threshold: \(Fmt.usd(max(0, limit - margin))). When the limit is raised, enter the new one.",
                   "Eşik: \(Fmt.usd(max(0, limit - margin))). Limit artınca yenisini gir."))
                .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button(T("Save", "Kaydet")) {
                    model.budget = limit; model.margin = margin; model.settingsChanged(); dismiss()
                }
                .keyboardShortcut(.defaultAction).disabled(limit <= 0)
            }
        }
        .padding(16)
        .frame(width: 300)
        .onAppear { limit = model.budgetSet ? model.budget : 0; margin = model.margin }
    }
}

struct NowCard: View {
    let model: AppModel
    var body: some View {
        let s = model.summary
        Card(title: T("Right now", "Şu an"),
             subtitle: s.lastTs > 0 ? T("Last call \(Fmt.ago(s.lastTs))", "Son çağrı \(Fmt.ago(s.lastTs))") : T("No calls yet", "Henüz çağrı yok")) {
            HStack(alignment: .top) {
                big(T("Today", "Bugün"), s.today)
                big(T("Last hour", "Son 1 saat"), s.lastHour)
            }
            let top = s.todayBySource.first?.bucket.usd ?? 0
            ForEach(s.todayBySource, id: \.source) { row in
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Swatch(color: Theme.color(row.source))
                        Text(model.name(row.source)).font(.system(size: 11)).foregroundStyle(Theme.text).lineLimit(1)
                        Spacer()
                        Text(Fmt.usd(row.bucket.usd)).font(.system(size: 11).monospacedDigit()).foregroundStyle(Theme.text)
                    }
                    ThinBar(value: top > 0 ? row.bucket.usd / top : 0, color: Theme.color(row.source))
                }
            }
        }
    }
    func big(_ title: String, _ b: Bucket) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.system(size: 11)).foregroundStyle(Theme.text2)
            Text(Fmt.usd(b.usd)).font(.system(size: 22, weight: .semibold)).foregroundStyle(Theme.text)
            Text(T("\(Fmt.tokens(b.tokens)) tokens", "\(Fmt.tokens(b.tokens)) token")).font(.system(size: 10)).foregroundStyle(Theme.text2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Analysis pane (filtered)

struct AnalysisPane: View {
    @Bindable var model: AppModel
    var body: some View {
        let s = model.summary
        VStack(alignment: .leading, spacing: 14) {
            FilterBar(model: model)
            Tiles(s: s)
            ChartCard(model: model)
            AppsCard(model: model, s: s)
            HStack(alignment: .top, spacing: 14) {
                TypesCard(s: s)
                ModelsCard(s: s)
            }
            .fixedSize(horizontal: false, vertical: true)
            ProjectsCard(model: model, s: s)
            Footer(s: s, demo: model.demo, priceText: model.priceSourceText)
        }
    }
}

struct FilterBar: View {
    @Bindable var model: AppModel
    var body: some View {
        HStack(spacing: 10) {
            Picker("", selection: $model.range) {
                ForEach(RangeChoice.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
            if model.range == .custom {
                DatePicker("", selection: $model.customFrom, displayedComponents: .date).labelsHidden().datePickerStyle(.compact)
                Text("–").foregroundStyle(Theme.text2)
                DatePicker("", selection: $model.customTo, displayedComponents: .date).labelsHidden().datePickerStyle(.compact)
            }
            Spacer(minLength: 8)
            Menu {
                ForEach(model.summary.allSources, id: \.self) { src in
                    Toggle(model.name(src), isOn: Binding(get: { !model.disabled.contains(src) }, set: { _ in model.toggle(src) }))
                }
                if !model.disabled.isEmpty {
                    Divider()
                    Button(T("Show all apps", "Tüm uygulamaları göster")) { model.disabled = [] }
                }
            } label: {
                Text(appsLabel)
            }
            .menuStyle(.button).fixedSize()
            Picker("", selection: $model.metric) {
                ForEach(Metric.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
        }
        .controlSize(.regular)
    }

    var appsLabel: String {
        let all = model.summary.allSources.count
        let on = all - model.disabled.count
        return on == all ? T("All apps", "Tüm uygulamalar") : T("\(on) of \(all) apps", "\(on)/\(all) uygulama")
    }
}
