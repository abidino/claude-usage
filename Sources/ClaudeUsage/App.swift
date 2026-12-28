import AppKit
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @Bindable var model: AppModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(T("Settings", "Ayarlar")).font(.system(size: 15, weight: .semibold))
            Form {
                Section(T("Budget (resets on the 1st)", "Bütçe (ay başında sıfırlanır)")) {
                    TextField(T("Limit (USD)", "Limit (USD)"), value: $model.budget, format: .number)
                    TextField(T("Request threshold: $ below the limit", "Talep eşiği: limitin kaç $ altı"), value: $model.margin, format: .number)
                    Text(T("When your limit is raised, type the new one here. Threshold is now \(Fmt.usd(max(0, model.budget - model.margin))).",
                           "Limit artınca buraya yeni limiti yaz. Eşik şu an \(Fmt.usd(max(0, model.budget - model.margin)))."))
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Section(T("App names", "Uygulama adları")) {
                    ForEach(model.summary.allSources, id: \.self) { entry in
                        TextField(entry.isEmpty ? "—" : entry, text: Binding(
                            get: { model.names[entry] ?? "" },
                            set: { model.names[entry] = $0 }), prompt: Text(Sources.defaultName(entry)))
                    }
                    Text(T("Claude Code tags each call with the app that made it. Leave empty for the default name.",
                           "Claude Code her çağrıyı onu yapan uygulamayla etiketler. Varsayılan ad için boş bırak."))
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }
                Section(T("General", "Genel")) {
                    Picker(T("Language", "Dil"), selection: $model.language) {
                        ForEach(AppLanguage.allCases) { Text($0.label).tag($0) }
                    }
                    Picker(T("Menu bar shows", "Menü çubuğunda"), selection: $model.menuBarShows) {
                        ForEach(MenuBarShows.allCases) { Text($0.title).tag($0) }
                    }
                    Toggle(T("Notify at the threshold and the limit", "Eşik ve limitte bildirim gönder"), isOn: $model.notify)
                    Toggle(T("Update prices daily (LiteLLM's public list on GitHub)", "Fiyatları her gün güncelle (GitHub'daki LiteLLM listesi)"), isOn: $model.autoPrices)
                    Toggle(T("Open at login", "Bilgisayar açılınca başlat"), isOn: Binding(
                        get: { SMAppService.mainApp.status == .enabled },
                        set: { on in try? on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() }))
                }
            }
            .formStyle(.grouped)
            HStack {
                Spacer()
                Button(T("Done", "Tamam")) { model.settingsChanged(); dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 480, height: 620)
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
            let root = DashboardPrint(model: model).frame(width: width).environment(\.colorScheme, dark ? .dark : .light)
            let host = NSHostingView(rootView: root)
            host.frame = NSRect(x: 0, y: 0, width: width, height: 800)
            let size = host.fittingSize
            host.frame = NSRect(x: 0, y: 0, width: width, height: size.height)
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
