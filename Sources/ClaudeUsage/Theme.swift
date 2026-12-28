import AppKit
import SwiftUI

extension Color {
    init(light: UInt32, dark: UInt32) {
        self.init(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
                           blue: CGFloat(hex & 0xff) / 255, alpha: 1)
        })
    }
}

enum Theme {
    static let page = Color(light: 0xf9f9f9, dark: 0x0b0b0b)
    static let pane = Color(light: 0xf0f1f3, dark: 0x141414)   // the month pane, set apart from the filtered page
    static let surface = Color(light: 0xffffff, dark: 0x191919)
    static let surface2 = Color(light: 0xf3f3f3, dark: 0x222222)
    static let text = Color(light: 0x191919, dark: 0xefefef)
    static let text2 = Color(light: 0x666666, dark: 0x9c9c9c)
    static let grid = Color(light: 0xe7e7e7, dark: 0x303030)
    static let border = Color(light: 0xe2e2e2, dark: 0x2c2c2c)
    static let accent = Color(light: 0x257de0, dark: 0x338ced)
    static let accentTrack = Color(light: 0xcce3fd, dark: 0x0e3d7e)
    static let good = Color(light: 0x0aac23, dark: 0x0aac23)
    static let warning = Color(light: 0xfbb315, dark: 0xfbb315)
    static let serious = Color(light: 0xf18a59, dark: 0xf18a59)
    static let critical = Color(light: 0xdc3c3d, dark: 0xdc3c3d)

    // Categorical slots, fixed per app (never by rank).
    static let series: [Color] = [
        Color(light: 0x257de0, dark: 0x338ced), Color(light: 0xf47230, dark: 0xe76624),
        Color(light: 0x00b894, dark: 0x00a888), Color(light: 0xf2a600, dark: 0xd28e05),
        Color(light: 0xee7fac, dark: 0xe24d8b), Color(light: 0x008a17, dark: 0x0aac23),
    ]
    static let other = Color(light: 0x9c9c9c, dark: 0x6b6b6b)

    /// Keyed by transcript entrypoint, so renaming an app never repaints it.
    private static let fixed = ["t3-code": 0, "sdk-ts": 1, "cli": 2, "claude-vscode": 3]
    nonisolated(unsafe) private static var extra: [String: Int] = [:]
    static func color(_ source: String) -> Color {
        if let i = fixed[source] { return series[i] }
        if extra[source] == nil { extra[source] = extra.count < 2 ? 4 + extra.count : -1 }
        let i = extra[source]!
        return i >= 0 ? series[i] : other
    }
    static func darkInk(_ source: String) -> Bool { source == "claude-vscode" }
}

struct Card<Content: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !title.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text)
                    if let subtitle { Text(subtitle).font(.system(size: 11)).foregroundStyle(Theme.text2) }
                }
            }
            content
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.border, lineWidth: 1))
    }
}

struct Swatch: View {
    let color: Color
    var body: some View { RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 9, height: 9) }
}
