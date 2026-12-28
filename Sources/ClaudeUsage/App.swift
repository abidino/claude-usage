import AppKit
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @Bindable var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            TabView {
                general.tabItem { Text(T("General", "Genel")) }
                budget.tabItem { Text(T("Budget", "Bütçe")) }
                apps.tabItem { Text(T("Apps", "Uygulamalar")) }
                AboutView(model: model).tabItem { Text(T("About", "Hakkında")) }
            }
            .padding(.horizontal, 20).padding(.top, 16)
            HStack {
                Spacer()
                Button(T("Done", "Tamam")) { model.settingsChanged(); dismiss() }.keyboardShortcut(.defaultAction)
            }
            .padding(20)
        }
        .frame(width: 540, height: 520)
    }

    var general: some View {
        Form {
            Picker(T("Language", "Dil"), selection: $model.language) {
                ForEach(AppLanguage.allCases) { Text($0.label).tag($0) }
            }
            Picker(T("Menu bar shows", "Menü çubuğunda"), selection: $model.menuBarShows) {
                ForEach(MenuBarShows.allCases) { Text($0.title).tag($0) }
            }
            Toggle(T("Notify at the threshold and the limit", "Eşikte ve limitte bildirim gönder"), isOn: $model.notify)
            Toggle(T("Update prices daily", "Fiyatları her gün güncelle"), isOn: $model.autoPrices)
            if Updater.available {
                Toggle(T("Check for app updates automatically", "Uygulama güncellemelerini otomatik denetle"),
                       isOn: Binding(get: { Updater.automatic }, set: { Updater.automatic = $0 }))
                LabeledContent(T("Version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")",
                                 "Sürüm \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")")) {
                    Button(T("Check for Updates…", "Güncellemeleri Denetle…")) { Updater.checkNow() }
                }
            }
            Toggle(T("Open at login", "Bilgisayar açılınca başlat"), isOn: Binding(
                get: { SMAppService.mainApp.status == .enabled },
                set: { on in try? on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() }))
        }
        .formStyle(.grouped)
    }

    var budget: some View {
        Form {
            Section {
                TextField(T("Monthly limit", "Aylık limit"), value: $model.budget, format: .currency(code: "USD").precision(.fractionLength(0)))
                TextField(T("Warn below the limit by", "Limitin altında uyar"), value: $model.margin, format: .currency(code: "USD").precision(.fractionLength(0)))
                LabeledContent(T("Threshold", "Eşik"), value: Fmt.usd(max(0, model.budget - model.margin)))
            }
            Section(T("Advanced", "Gelişmiş")) {
                Toggle(T("Correct with LiteLLM gateway reports", "LiteLLM gateway raporlarıyla düzelt"), isOn: $model.gatewayCorrection)
            }
        }
        .formStyle(.grouped)
    }

    var apps: some View {
        Form {
            ForEach(model.summary.allSources, id: \.self) { entry in
                TextField(entry.isEmpty ? "—" : entry, text: Binding(
                    get: { model.names[entry] ?? "" },
                    set: { model.names[entry] = $0 }), prompt: Text(Sources.defaultName(entry)))
            }
        }
        .formStyle(.grouped)
    }
}

/// Everything the dashboard no longer explains inline.
struct AboutView: View {
    let model: AppModel
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    AppMark()
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Claude Usage").font(.system(size: 14, weight: .semibold))
                        Text(T("Version \(appVersion)", "Sürüm \(appVersion)")).font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
                section(T("How it is calculated", "Nasıl hesaplanır"),
                        T("Claude Code records every API call on this Mac, with its token usage and the app that made it, under ~/.claude/projects. Claude Usage adds those calls up and prices each one by its model: input, cache writes, cache reads and output.",
                          "Claude Code bu Mac'teki her API çağrısını, token kullanımı ve çağrıyı yapan uygulamayla birlikte ~/.claude/projects altına kaydeder. Claude Usage bu çağrıları toplar ve her birini kendi modelinin fiyatıyla hesaplar: girdi, cache yazma, cache okuma ve çıktı."))
                section(T("Prices", "Fiyatlar"), model.priceSourceText)
                section(T("Why your bill can differ", "Faturan neden farklı olabilir"),
                        T("• Discounts or a negotiated contract.\n• A gateway or proxy with its own price list.\n• Background requests and interrupted replies that are billed but never written to a transcript, usually a few percent.\n• Usage from other computers, claude.ai or other tools is not on this Mac.",
                          "• İndirim veya özel sözleşme.\n• Kendi fiyat listesini kullanan bir gateway veya proxy.\n• Faturalanan ama kayda yazılmayan arka plan istekleri ve yarıda kesilen yanıtlar; genelde birkaç yüzde.\n• Başka bilgisayarlardan, claude.ai'dan veya başka araçlardan yapılan kullanım bu Mac'te görünmez."))
                section(T("LiteLLM gateway correction", "LiteLLM gateway düzeltmesi"),
                        T("If your traffic goes through a LiteLLM proxy with a budget, its \"Budget has been exceeded\" answers carry the proxy's own count and land in your transcripts. With the correction on (Settings → Budget), the month starts from the latest of those counts and adds later spend times the gap measured between them.",
                          "Trafiğin bütçeli bir LiteLLM proxy'den geçiyorsa, proxy'nin \"Budget has been exceeded\" cevapları kendi sayımını içerir ve kayıtlarına düşer. Düzeltme açıkken (Ayarlar → Bütçe) ay, bu sayımların en sonuncusundan başlar; sonraki harcama, aralarında ölçülen farkla eklenir."))
                section(T("Your data", "Verilerin"),
                        T("Transcripts never leave this Mac. Claude Code deletes transcripts older than 30 days; Claude Usage keeps every call it saw in ~/Library/Application Support/ClaudeUsage. The only network request is the daily price list download from GitHub.",
                          "Kayıtların bu Mac'ten çıkmaz. Claude Code 30 günden eski kayıtları siler; Claude Usage gördüğü her çağrıyı ~/Library/Application Support/ClaudeUsage altında saklar. Tek ağ isteği, GitHub'dan günlük fiyat listesi indirmesidir."))
                Text(T("Not affiliated with Anthropic.", "Anthropic ile bağlantılı değildir.")).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            .padding(.vertical, 12).padding(.horizontal, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    var appVersion: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev" }

    func section(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 12, weight: .semibold))
            Text(text).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct MenuBarPanel: View {
    @Bindable var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let b = model.budgetState
        VStack(alignment: .leading, spacing: 10) {
            Text(T("\(Fmt.month(b.monthStart)) budget", "\(Fmt.month(b.monthStart)) bütçesi")).font(.system(size: 11)).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline) {
                Text(Fmt.usd(b.estimate)).font(.system(size: 26, weight: .semibold))
                if model.budgetSet { Text("/ \(Fmt.usd(b.budget))").foregroundStyle(.secondary) }
            }
            ThinBar(value: b.budget > 0 ? b.estimate / b.budget : 0,
                    color: b.status == .good ? Theme.accent : b.status == .warning ? Theme.warning : b.status == .serious ? Theme.serious : Theme.critical)
            HStack {
                VStack(alignment: .leading) {
                    Text(T("Today", "Bugün")).font(.system(size: 10)).foregroundStyle(.secondary)
                    Text(Fmt.usd(model.summary.today.usd)).font(.system(size: 13, weight: .semibold))
                }
                Spacer()
                VStack(alignment: .trailing) {
                    Text(T("To threshold", "Eşiğe kalan")).font(.system(size: 10)).foregroundStyle(.secondary)
                    Text(b.toThreshold > 0 ? Fmt.usd(b.toThreshold) : T("Passed", "Aşıldı")).font(.system(size: 13, weight: .semibold))
                }
            }
            Divider()
            HStack {
                Button(T("Open dashboard", "Paneli aç")) { openWindow(id: "main"); NSApp.activate(ignoringOtherApps: true) }
                    .keyboardShortcut(.defaultAction)
                Button(T("Refresh", "Yenile")) { model.refresh() }
                Spacer()
                Button(T("Quit", "Çık")) { NSApp.terminate(nil) }
            }
            .controlSize(.small)
            Text(model.lastScan.map { T("Updated \(Fmt.time($0))", "Güncellendi \(Fmt.time($0))") } ?? "").font(.system(size: 10)).foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(width: 270)
        .id(model.language)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

@main
struct ClaudeUsageApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model: AppModel

    init() {
        let args = CommandLine.arguments
        let m = AppModel(demo: args.contains("--demo"))
        _model = State(initialValue: m)
        if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
            Snapshot.run(model: m, path: args[i + 1])
        } else {
            m.start()
            if !m.demo { Updater.start() }
        }
    }

    var body: some Scene {
        Window("Claude Usage", id: "main") {
            DashboardView(model: model)
                .frame(minWidth: 1180, minHeight: 700)
        }
        .defaultSize(width: 1420, height: 920)

        MenuBarExtra {
            MenuBarPanel(model: model)
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "dollarsign.circle")
                if !model.menuBarTitle.isEmpty { Text(model.menuBarTitle) }
            }
        }
        .menuBarExtraStyle(.window)
    }
}

/// `ClaudeUsage --snapshot out.png [--demo] [--dark] [--lang en|tr] [--range today|d7|d14|d30|month] [--tokens]`
/// renders the dashboard to a PNG and exits.
@MainActor
enum Snapshot {
    static func run(model: AppModel, path: String) {
        let args = CommandLine.arguments
        let dark = args.contains("--dark")
        if let i = args.firstIndex(of: "--lang"), i + 1 < args.count {
            L10n.apply(args[i + 1] == "tr" ? .tr : .en)
            model.recompute()
        }
        if let i = args.firstIndex(of: "--range"), i + 1 < args.count, let r = RangeChoice(rawValue: args[i + 1]) { model.range = r }
        if args.contains("--tokens") { model.metric = .tokens }
        Task { @MainActor in
            NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            let t0 = Date()
            model.refresh()
            while model.scanning { try? await Task.sleep(nanoseconds: 100_000_000) }
            // Render the real AppKit-backed view (segmented controls, menus) in an offscreen window.
            let width: CGFloat = 1420
            let settings = args.contains("--settings")
            let root = Group {
                if settings { AboutView(model: model).padding(24).frame(width: 540).background(Theme.surface) }
                else { DashboardPrint(model: model).frame(width: width) }
            }
            .environment(\.colorScheme, dark ? .dark : .light)
            let host = NSHostingView(rootView: root)
            host.frame = NSRect(x: 0, y: 0, width: settings ? 540 : width, height: 800)
            let size = host.fittingSize
            host.frame = NSRect(x: 0, y: 0, width: settings ? 540 : width, height: size.height)
            let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            window.contentView = host
            window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
            window.orderFrontRegardless()
            host.layoutSubtreeIfNeeded()
            try? await Task.sleep(nanoseconds: 800_000_000)
            if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
                host.cacheDisplay(in: host.bounds, to: rep)
                if let png = rep.representation(using: .png, properties: [:]) { try? png.write(to: URL(fileURLWithPath: path)) }
            }
            print("scan+render \(Int(Date().timeIntervalSince(t0) * 1000)) ms, records \(model.summary.recordCount), estimate \(model.budgetState.estimate), factor \(model.budgetState.factor), local month \(model.budgetState.localMonth)")
            exit(0)
        }
    }
}
