import Foundation

enum AppLanguage: String, CaseIterable, Identifiable {
    case system, en, tr
    var id: String { rawValue }
    var label: String {
        switch self { case .system: T("System", "Sistem"); case .en: "English"; case .tr: "Türkçe" }
    }
}

/// Tiny two-language string table: every UI string is written as T("English", "Türkçe") at its call site.
enum L10n {
    nonisolated(unsafe) private(set) static var isTurkish = false

    static func apply(_ choice: AppLanguage) {
        switch choice {
        case .en: isTurkish = false
        case .tr: isTurkish = true
        case .system: isTurkish = (Locale.preferredLanguages.first ?? "en").hasPrefix("tr")
        }
        Fmt.reset()
    }

    static var locale: Locale { Locale(identifier: isTurkish ? "tr_TR" : "en_US") }
}

@inline(__always)
func T(_ en: String, _ tr: String) -> String { L10n.isTurkish ? tr : en }

/// Claude Code writes an `entrypoint` on every transcript line; these are the ones it is known to use.
enum Sources {
    static let known: [String: (en: String, tr: String)] = [
        "cli": ("Claude Code (terminal)", "Claude Code (terminal)"),
        "t3-code": ("T3 Code", "T3 Code"),
        "claude-vscode": ("VS Code", "VS Code"),
        "sdk-ts": ("Agent SDK (TypeScript)", "Agent SDK (TypeScript)"),
        "sdk-py": ("Agent SDK (Python)", "Agent SDK (Python)"),
        "sdk-cli": ("Agent SDK (CLI)", "Agent SDK (CLI)"),
        "claude-desktop": ("Claude Desktop", "Claude Desktop"),
    ]
    static let order = ["t3-code", "sdk-ts", "cli", "claude-vscode"]

    static func defaultName(_ entry: String) -> String {
        if entry.isEmpty { return T("Other", "Diğer") }
        if let k = known[entry] { return T(k.en, k.tr) }
        return entry
    }
}
