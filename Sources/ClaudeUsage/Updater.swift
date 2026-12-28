import AppKit
import Sparkle
import SwiftUI

/// In-app updates through Sparkle. The feed is the appcast attached to the latest GitHub release;
/// every update is checked against the EdDSA public key in Info.plist before it is installed.
/// Settings live in the user's defaults, so an update never resets them.
@MainActor
enum Updater {
    private static var controller: SPUStandardUpdaterController?

    /// Only a bundled build has a feed; `swift run` and snapshots skip the updater.
    static func start() {
        guard controller == nil, Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil else { return }
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
        // Test hook: check, download and stage an update right away, installed when the app quits.
        if CommandLine.arguments.contains("--check-updates-now") {
            controller?.updater.automaticallyDownloadsUpdates = true
            controller?.updater.checkForUpdatesInBackground()
        }
    }

    static var available: Bool { controller != nil }

    static func checkNow() {
        NSApp.activate(ignoringOtherApps: true)
        controller?.checkForUpdates(nil)
    }

    static var automatic: Bool {
        get { controller?.updater.automaticallyChecksForUpdates ?? false }
        set { controller?.updater.automaticallyChecksForUpdates = newValue }
    }
}

extension View {
    /// A pointing hand over things you can click.
    func clickable() -> some View {
        onHover { inside in if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() } }
    }
}

/// An icon button that shows a soft background when hovered, so it reads as clickable.
struct HoverIconButton: View {
    let symbol: String
    let help: String
    let action: () -> Void
    @State private var hovering = false
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(hovering ? Theme.text : Theme.text2)
                .frame(width: 28, height: 28)
                .background(hovering ? Theme.surface : .clear, in: RoundedRectangle(cornerRadius: 7))
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(hovering ? Theme.border : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .onHover { hovering = $0 }
        .clickable()
    }
}
