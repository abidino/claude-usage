import AppKit
import SwiftUI

enum Spacing {
    static let page: CGFloat = 24      // around each pane
    static let gap: CGFloat = 16       // between cards
    static let card: CGFloat = 20      // inside a card
}

/// Two parts that never mix: the month on the left (no filter touches it)
/// and the analysis on the right, where the range, app and metric filters apply.
struct DashboardView: View {
    @Bindable var model: AppModel
    @State private var showSettings = false

    var body: some View {
        HStack(spacing: 0) {
            ScrollView { MonthPane(model: model, showSettings: $showSettings).padding(Spacing.page) }
                .frame(width: MonthPane.width)
                .background(Theme.pane)
            Rectangle().fill(Theme.border).frame(width: 1)
            ScrollView { AnalysisPane(model: model).padding(Spacing.page) }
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
            MonthPane(model: model, showSettings: .constant(false)).padding(Spacing.page)
                .frame(width: MonthPane.width).frame(maxHeight: .infinity, alignment: .top).background(Theme.pane)
            Rectangle().fill(Theme.border).frame(width: 1)
            AnalysisPane(model: model).padding(Spacing.page).background(Theme.page)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Month pane

struct MonthPane: View {
    static let width: CGFloat = 340
    @Bindable var model: AppModel
    @Binding var showSettings: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.gap) {
            HStack(spacing: 10) {
                AppMark()
                VStack(alignment: .leading, spacing: 2) {
                    Text("Claude Usage").font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.text)
                    Text(updatedText).font(.system(size: 11)).foregroundStyle(Theme.text2)
                }
                Spacer()
                HoverIconButton(symbol: "arrow.clockwise", help: T("Refresh", "Yenile")) { model.refresh() }
                    .disabled(model.scanning)
                HoverIconButton(symbol: "gearshape", help: T("Settings", "Ayarlar")) { showSettings = true }
            }
            .padding(.top, 12)   // clear the window's traffic lights
            .padding(.bottom, 8)
            BudgetPanel(model: model)
            NowCard(model: model)
            if model.demo {
                Text(T("Demo data", "Demo verisi")).font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.text2)
                    .padding(.horizontal, 8).padding(.vertical, 3).overlay(Capsule().strokeBorder(Theme.border))
            }
        }
    }

    var updatedText: String {
        if model.scanning { return T("Updating…", "Güncelleniyor…") }
        return model.lastScan.map { T("Updated \(Fmt.time($0))", "Güncellendi \(Fmt.time($0))") } ?? " "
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
        .frame(width: 30, height: 30)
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
        case .serious: (T("Threshold passed", "Eşik aşıldı"), "exclamationmark.circle.fill", Theme.serious)
        case .critical: (T("Over limit", "Limit aşıldı"), "xmark.circle.fill", Theme.critical)
        }
    }
    var fill: Color {
        switch b.status { case .good: Theme.accent; case .warning: Theme.warning; case .serious: Theme.serious; case .critical: Theme.critical }
    }

    var body: some View {
        Card(title: Fmt.month(b.monthStart)) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(Fmt.usd(b.estimate)).font(.system(size: 34, weight: .semibold)).foregroundStyle(Theme.text)
                        .minimumScaleFactor(0.6).lineLimit(1)
                    if model.budgetSet {
                        Text("/ \(Fmt.usd(b.budget))").font(.system(size: 15)).foregroundStyle(Theme.text2)
                    }
                    Spacer(minLength: 0)
                    Button { editing = true } label: {
                        Label(T("Edit", "Düzenle"), systemImage: "pencil").font(.system(size: 11, weight: .medium))
                    }
                    .buttonStyle(.bordered).controlSize(.small)
                    .help(T("Set your monthly limit", "Aylık limitini ayarla"))
                    .clickable()
                    .popover(isPresented: $editing, arrowEdge: .trailing) { LimitEditor(model: model) }
                }
                if model.budgetSet {
                    VStack(alignment: .leading, spacing: 14) {
                        BudgetBar(b: b, fill: fill)
                        HStack {
                            Label { Text(status.0).foregroundStyle(Theme.text) } icon: { Image(systemName: status.1).foregroundStyle(status.2) }
                                .font(.system(size: 12, weight: .medium))
                            Spacer()
                            Text(Fmt.pct(b.budget > 0 ? b.estimate / b.budget : 0)).font(.system(size: 12, weight: .semibold).monospacedDigit())
                                .foregroundStyle(Theme.text2)
                        }
                    }
                    VStack(spacing: 12) {
                        Row(k: T("Left to threshold", "Eşiğe kalan"), v: b.toThreshold > 0 ? Fmt.usd(b.toThreshold) : "—")
                        Row(k: T("Threshold", "Eşik"), v: Fmt.usd(b.threshold))
                        Row(k: T("Daily average", "Günlük ortalama"), v: Fmt.usd(b.avgDaily))
                        Row(k: T("Threshold reached", "Eşiğe ulaşma"), v: thresholdValue)
                    }
                    if model.gatewayCorrection, b.unseen > 0.005 {
                        VStack(spacing: 8) {
                            Row(k: T("In transcripts", "Kayıtlarda"), v: Fmt.usd(b.localMonth), minor: true)
                            Row(k: T("Gateway difference", "Gateway farkı"), v: "+ " + Fmt.usd(b.unseen), minor: true)
                        }
                        .padding(.top, 2)
                    }
                } else {
                    Button(T("Set monthly limit", "Aylık limit belirle")) { editing = true }
                        .buttonStyle(.borderedProminent).clickable()
                }
            }
        }
    }

    var thresholdValue: String {
        guard let d = b.thresholdDate else { return "—" }
        return b.estimate >= b.threshold ? T("Reached", "Ulaşıldı") : Fmt.day(d)
    }
}

struct Row: View {
    let k: String, v: String
    var minor = false
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(k).font(.system(size: 12)).foregroundStyle(Theme.text2)
            Spacer(minLength: 12)
            Text(v).font(.system(size: minor ? 12 : 13, weight: minor ? .regular : .semibold).monospacedDigit())
                .foregroundStyle(minor ? Theme.text2 : Theme.text)
        }
    }
}

/// Spend against the limit, with a tick at the threshold.
struct BudgetBar: View {
    let b: BudgetState
    let fill: Color
    var body: some View {
        GeometryReader { g in
            let maxV = max(b.budget, b.estimate, 1)
            let w = g.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.accentTrack)
                Capsule().fill(fill).frame(width: max(6, min(1, b.estimate / maxV) * w))
                RoundedRectangle(cornerRadius: 1).fill(Theme.text.opacity(0.75)).frame(width: 2, height: 16)
                    .offset(x: min(w - 2, b.threshold / maxV * w - 1))
            }
        }
        .frame(height: 8)
        .padding(.vertical, 4)
        .help(T("Threshold \(Fmt.usd(b.threshold))", "Eşik \(Fmt.usd(b.threshold))"))
    }
}

struct LimitEditor: View {
    @Bindable var model: AppModel
    @State private var limit: Double = 0
    @State private var margin: Double = 100
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(T("Monthly limit", "Aylık limit")).font(.system(size: 13, weight: .semibold))
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                GridRow {
                    Text(T("Limit", "Limit")).foregroundStyle(.secondary)
                    TextField("", value: $limit, format: .currency(code: "USD").precision(.fractionLength(0))).textFieldStyle(.roundedBorder).frame(width: 120)
                }
                GridRow {
                    Text(T("Warn below limit by", "Limitin altında uyar")).foregroundStyle(.secondary)
                    TextField("", value: $margin, format: .currency(code: "USD").precision(.fractionLength(0))).textFieldStyle(.roundedBorder).frame(width: 120)
                }
            }
            .font(.system(size: 12))
            HStack {
                Spacer()
                Button(T("Cancel", "Vazgeç")) { dismiss() }
                Button(T("Save", "Kaydet")) {
                    model.budget = limit; model.margin = margin; model.settingsChanged(); dismiss()
                }
                .keyboardShortcut(.defaultAction).disabled(limit <= 0)
            }
        }
        .padding(18)
        .frame(width: 320)
        .onAppear { limit = model.budgetSet ? model.budget : 0; margin = model.margin }
    }
}

struct NowCard: View {
    let model: AppModel
    var body: some View {
        let s = model.summary
        Card(title: T("Right now", "Şu an")) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top) {
                    big(T("Today", "Bugün"), s.today)
                    big(T("Last hour", "Son 1 saat"), s.lastHour)
                }
                if !s.todayBySource.isEmpty {
                    let top = s.todayBySource.first?.bucket.usd ?? 0
                    VStack(spacing: 10) {
                        ForEach(s.todayBySource, id: \.source) { row in
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Swatch(color: Theme.color(row.source))
                                    Text(model.name(row.source)).font(.system(size: 12)).foregroundStyle(Theme.text).lineLimit(1)
                                    Spacer()
                                    Text(Fmt.usd(row.bucket.usd)).font(.system(size: 12).monospacedDigit()).foregroundStyle(Theme.text)
                                }
                                ThinBar(value: top > 0 ? row.bucket.usd / top : 0, color: Theme.color(row.source))
                            }
                        }
                    }
                }
            }
        }
    }
    func big(_ title: String, _ b: Bucket) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 11)).foregroundStyle(Theme.text2)
            Text(Fmt.usd(b.usd)).font(.system(size: 22, weight: .semibold)).foregroundStyle(Theme.text)
            Text(T("\(Fmt.tokens(b.tokens)) tokens", "\(Fmt.tokens(b.tokens)) token")).font(.system(size: 11)).foregroundStyle(Theme.text2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Analysis pane

struct AnalysisPane: View {
    @Bindable var model: AppModel
    var body: some View {
        let s = model.summary
        VStack(alignment: .leading, spacing: Spacing.gap) {
            FilterBar(model: model).padding(.bottom, 4)
            Tiles(s: s)
            ChartCard(model: model)
            AppsCard(model: model, s: s)
            HStack(alignment: .top, spacing: Spacing.gap) {
                TypesCard(s: s)
                ModelsCard(s: s)
            }
            .fixedSize(horizontal: false, vertical: true)
            ProjectsCard(model: model, s: s)
        }
    }
}

struct FilterBar: View {
    @Bindable var model: AppModel
    var body: some View {
        HStack(spacing: 12) {
            Picker("", selection: $model.range) {
                ForEach(RangeChoice.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
            if model.range == .custom {
                DatePicker("", selection: $model.customFrom, displayedComponents: .date).labelsHidden().datePickerStyle(.compact)
                Text("–").foregroundStyle(Theme.text2)
                DatePicker("", selection: $model.customTo, displayedComponents: .date).labelsHidden().datePickerStyle(.compact)
            }
            Spacer(minLength: 12)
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
    }

    var appsLabel: String {
        let all = model.summary.allSources.count
        let on = all - model.disabled.count
        return on == all ? T("All apps", "Tüm uygulamalar") : T("\(on) of \(all) apps", "\(on)/\(all) uygulama")
    }
}
