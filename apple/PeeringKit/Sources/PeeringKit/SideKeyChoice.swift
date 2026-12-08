import Foundation
import RemoteCore

/// What the small key beside the joystick does for the Mac's frontmost app. `nil` means plain Back (⌘←).
public enum SideKeyChoice {
    public enum ApplicationKind: Equatable, Sendable {
        case navigates, plays, edits, terminal
    }

    /// Bundle ids are matched whole or by prefix, so a vendor's betas and editions land in the same kind.
    static let kinds: [(prefix: String, kind: ApplicationKind)] = [
        ("com.apple.Safari", .navigates), ("com.google.Chrome", .navigates), ("org.mozilla.firefox", .navigates),
        ("company.thebrowser.Browser", .navigates), ("com.microsoft.edgemac", .navigates), ("com.brave.Browser", .navigates),
        ("com.apple.finder", .navigates), ("com.apple.systempreferences", .navigates), ("com.apple.Music", .plays),
        ("com.apple.TV", .plays), ("com.apple.QuickTimePlayerX", .plays), ("org.videolan.vlc", .plays),
        ("com.spotify.client", .plays), ("com.colliderli.iina", .plays), ("com.apple.podcasts", .plays),
        ("com.apple.dt.Xcode", .edits), ("com.microsoft.VSCode", .edits), ("com.todesktop.230313mzl4w4u92", .edits),
        ("com.apple.TextEdit", .edits), ("com.apple.iWork.Pages", .edits), ("com.microsoft.Word", .edits),
        ("com.sublimetext", .edits), ("com.jetbrains", .edits), ("dev.zed.Zed", .edits), ("com.apple.Notes", .edits),
        ("com.figma.Desktop", .edits), ("com.apple.Terminal", .terminal), ("com.googlecode.iterm2", .terminal),
        ("dev.warp.Warp", .terminal), ("com.mitchellh.ghostty", .terminal),
    ]

    public static func kind(forBundleID bundleID: String?) -> ApplicationKind? {
        guard let bundleID else { return nil }
        return kinds.first { bundleID.hasPrefix($0.prefix) }?.kind
    }

    /// A known kind decides; any other app keeps Back.
    public static func action(forBundleID bundleID: String?) -> SuggestedAction? {
        switch kind(forBundleID: bundleID) {
        case .navigates: nil
        case .plays: playPause
        case .edits: SuggestedActionCatalog.general.first { $0.id == "general.undo" }
        case .terminal: interrupt
        case nil: nil
        }
    }

    public static let back = SuggestedAction(
        id: "side.back", title: String(localized: "Back"), purpose: "Go back",
        symbol: "chevron.backward", keyCode: 123, modifiers: .command
    )

    /// The keys around the joystick: the app's own key (Back where none fits) first, then the app's fixed shortcuts, one per keystroke.
    public static func orbit(forBundleID bundleID: String?, fallback: [SuggestedAction], count: Int) -> [SuggestedAction] {
        let first = action(forBundleID: bundleID) ?? back
        var taken: Set<SuggestedAction.Keystroke> = [first.keystroke]
        let rest = fallback.filter { taken.insert($0.keystroke).inserted }
        return Array(([first] + rest).prefix(count))
    }

    static let playPause = SuggestedAction(
        id: "side.playpause", title: String(localized: "Play"), purpose: "Play or pause",
        symbol: "playpause.fill", keyCode: 49, modifiers: []
    )

    static let interrupt = SuggestedAction(
        id: "side.interrupt", title: String(localized: "Stop"), purpose: "Interrupt the running command",
        symbol: "stop.circle", keyCode: 8, modifiers: .control
    )
}
