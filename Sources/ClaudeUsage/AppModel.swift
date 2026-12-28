import Foundation
import Observation
import UserNotifications

enum RangeChoice: String, CaseIterable, Identifiable {
    case today, d7, d14, d30, month, custom
    var id: String { rawValue }
    var title: String {
        switch self {
        case .today: T("Today", "Bugün"); case .d7: T("7 days", "7 gün"); case .d14: T("14 days", "14 gün")
        case .d30: T("30 days", "30 gün"); case .month: T("This month", "Bu ay"); case .custom: T("Custom", "Özel")
        }
    }
}

enum Metric: String, CaseIterable, Identifiable {
    case usd, tokens
    var id: String { rawValue }
    var title: String { self == .usd ? T("Dollars", "Dolar") : T("Tokens", "Token") }
}

enum MenuBarShows: String, CaseIterable, Identifiable {
    case estimate, today, none
    var id: String { rawValue }
    var title: String {
        switch self {
        case .estimate: T("This month's spend", "Bu ayki harcama")
        case .today: T("Today's spend", "Bugünkü harcama")
        case .none: T("Icon only", "Sadece simge")
        }
    }
}

@MainActor @Observable
final class AppModel {
    static let refreshInterval: TimeInterval = 15 * 60

    // Settings (UserDefaults)
    var budget: Double { didSet { save("budget", budget); budgetSet = true } }
    /// False until the user enters a monthly limit; everyone's is different.
    private(set) var budgetSet: Bool
    var margin: Double { didSet { save("margin", margin) } }
    var notify: Bool { didSet { save("notify", notify) } }
    var menuBarShows: MenuBarShows { didSet { save("menuBarShows", menuBarShows.rawValue) } }
    var language: AppLanguage { didSet { save("language", language.rawValue); L10n.apply(language); recompute() } }
    /// Display names the user gave to transcript entrypoints, e.g. "sdk-ts" -> "Release Bot".
    var names: [String: String] { didSet { save("names", names) } }
    /// Download LiteLLM's public price list at most once a day.
    var autoPrices: Bool { didSet { save("autoPrices", autoPrices); if autoPrices { updatePricesIfStale() } } }
    /// Advanced, off by default: correct the month with a LiteLLM gateway's own "Budget has been exceeded" counts.
    var gatewayCorrection: Bool { didSet { save("gatewayCorrection", gatewayCorrection); recompute() } }

    // View state
    var range: RangeChoice = .d30 { didSet { recompute() } }
    var customFrom = Calendar.current.date(byAdding: .day, value: -6, to: Date())! { didSet { if range == .custom { recompute() } } }
    var customTo = Date() { didSet { if range == .custom { recompute() } } }
    var metric: Metric = .usd
    var disabled = Set<String>() { didSet { recompute() } }

    // Data
    private(set) var summary = Summary()
    private(set) var budgetState = BudgetState()
    private(set) var lastScan: Date?
    private(set) var scanning = false
    private(set) var pricesUpdatedAt: Date? = PriceBook.shared.fetchedAt
    private var fetchingPrices = false
    let demo: Bool
    private let ledger: Ledger?
    private var records: [UsageRecord] = []
    private var anchors: [Anchor] = []
    private var timer: Timer?
    private let defaults = UserDefaults.standard

    init(demo: Bool = false) {
        self.demo = demo
        Self.migrateLegacyDefaults()
        let d = UserDefaults.standard
        budgetSet = demo || d.object(forKey: "budget") != nil
        budget = demo ? 400 : d.object(forKey: "budget") as? Double ?? 0
        margin = demo ? 50 : d.object(forKey: "margin") as? Double ?? 100
        notify = d.object(forKey: "notify") as? Bool ?? true
        menuBarShows = MenuBarShows(rawValue: d.string(forKey: "menuBarShows") ?? "") ?? .estimate
        let lang = AppLanguage(rawValue: d.string(forKey: "language") ?? "") ?? .system
        language = lang
        names = demo ? [:] : d.dictionary(forKey: "names") as? [String: String] ?? [:]
        autoPrices = demo ? false : d.object(forKey: "autoPrices") as? Bool ?? true
        gatewayCorrection = demo ? false : d.object(forKey: "gatewayCorrection") as? Bool ?? false
        L10n.apply(lang)
        if demo {
            ledger = nil
            (records, anchors) = DemoData.make()
            lastScan = Date()
        } else {
            ledger = Ledger()
            records = ledger!.records
            anchors = ledger!.anchors
        }
        recompute()
    }

    /// Settings of the earlier build lived under another bundle id.
    private static func migrateLegacyDefaults() {
        let d = UserDefaults.standard
        guard d.object(forKey: "budget") == nil, let old = UserDefaults(suiteName: "local.abidino.claude-usage") else { return }
        for key in ["budget", "margin", "notify", "menuBarShows"] { if let v = old.object(forKey: key) { d.set(v, forKey: key) } }
    }

    func start() {
        refresh()
        let t = Timer(timeInterval: Self.refreshInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        t.tolerance = 60
        RunLoop.main.add(t, forMode: .common)
        timer = t
        if notify { UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in } }
    }

    /// Reads only what was appended since the last scan, off the main thread.
    func refresh() {
        guard let ledger, !scanning else { return }
        scanning = true
        Task.detached(priority: .utility) {
            ledger.scan()
            let recs = ledger.records, anc = ledger.anchors
            await MainActor.run {
                self.records = recs
                self.anchors = anc
                self.lastScan = Date()
                self.scanning = false
                self.recompute()
                self.checkNotification()
                self.updatePricesIfStale()
            }
        }
    }

    /// Fetches the price list when it is older than a day, then reprices every call.
    func updatePricesIfStale() {
        guard autoPrices, !demo, !fetchingPrices, PriceBook.shared.isStale(), let ledger else { return }
        fetchingPrices = true
        Task.detached(priority: .utility) {
            let changed = await PriceBook.shared.update()
            if changed { ledger.reprice() }
            let recs = ledger.records
            await MainActor.run {
                self.fetchingPrices = false
                self.pricesUpdatedAt = PriceBook.shared.fetchedAt
                if changed { self.records = recs; self.recompute() }
            }
        }
    }

    var priceSourceText: String {
        if let at = pricesUpdatedAt {
            return T("LiteLLM's public list (\(PriceBook.shared.remoteModelCount) Claude models), updated \(Fmt.day(at)) \(Fmt.time(at)); built-in list (\(PriceBook.builtInDate)) as fallback.",
                     "LiteLLM'in açık listesi (\(PriceBook.shared.remoteModelCount) Claude modeli), güncelleme \(Fmt.day(at)) \(Fmt.time(at)); yedek olarak yerleşik liste (\(PriceBook.builtInDate)).")
        }
        return T("Built-in Claude API list prices (\(PriceBook.builtInDate)).",
                 "Yerleşik Claude API liste fiyatları (\(PriceBook.builtInDate)).")
    }

    var bounds: (Date, Date) {
        let cal = Calendar.current, now = Date()
        switch range {
        case .today: return (now, now)
        case .d7: return (cal.date(byAdding: .day, value: -6, to: now)!, now)
        case .d14: return (cal.date(byAdding: .day, value: -13, to: now)!, now)
        case .d30: return (cal.date(byAdding: .day, value: -29, to: now)!, now)
        case .month: return (cal.date(from: cal.dateComponents([.year, .month], from: now))!, now)
        case .custom: return customFrom <= customTo ? (customFrom, customTo) : (customTo, customFrom)
        }
    }

    func recompute() {
        let (f, t) = bounds
        summary = Summarizer.summarize(records, from: f, to: t, disabled: disabled)
        budgetState = Summarizer.budget(records, anchors: anchors, budget: budget, margin: margin, defaultFactor: 1.0,
                                        useAnchors: gatewayCorrection)
    }

    func settingsChanged() { recompute(); checkNotification() }

    func name(_ entry: String) -> String {
        if let n = names[entry]?.trimmingCharacters(in: .whitespaces), !n.isEmpty { return n }
        return Sources.defaultName(entry)
    }

    func toggle(_ source: String) {
        if disabled.contains(source) { disabled.remove(source) }
        else if summary.allSources.count - disabled.count > 1 { disabled.insert(source) }
    }

    var menuBarTitle: String {
        switch menuBarShows {
        case .estimate: Fmt.usdShort(budgetState.estimate)
        case .today: Fmt.usdShort(summary.today.usd)
        case .none: ""
        }
    }

    private func checkNotification() {
        guard notify, !demo, budgetSet, budget > 0 else { return }
        let b = budgetState
        let key = "notified-\(Summarizer.dayInt(b.monthStart))-\(Int(b.budget))"
        let done = defaults.integer(forKey: key)
        var level = 0, body = ""
        if b.estimate >= b.budget {
            level = 2
            body = T("About \(Fmt.usd(b.estimate)) spent this month; you reached the \(Fmt.usd(b.budget)) limit.",
                     "Bu ay yaklaşık \(Fmt.usd(b.estimate)) harcandı; \(Fmt.usd(b.budget)) limitine ulaştın.")
        } else if b.estimate >= b.threshold {
            level = 1
            body = T("About \(Fmt.usd(b.estimate)) spent this month. Time to ask for a higher limit.",
                     "Bu ay yaklaşık \(Fmt.usd(b.estimate)) harcandı. Limit artırma talebini şimdi açmanın zamanı.")
        }
        guard level > done else { return }
        defaults.set(level, forKey: key)
        let content = UNMutableNotificationContent()
        content.title = T("Claude budget alert", "Claude bütçe uyarısı")
        content.body = body
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: key, content: content, trigger: nil))
    }

    private func save(_ key: String, _ value: Any) { if !demo { defaults.set(value, forKey: key) } }
}
