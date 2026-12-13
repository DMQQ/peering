import PeeringKit
import RemoteCore
import SSHCore
import SwiftUI
import UIKit

/// Drawn from this list so a new screen needs a new case, and the switch in ``HostPickerView/content(for:)`` fails to compile without one.
private enum Screen: CaseIterable, Identifiable {
    case connect, servers, settings

    var id: Self { self }

    /// Localized here: `Label(item.title, ...)` takes a String as is and never looks it up.
    var title: String {
        switch self {
        case .connect: String(localized: "Connect")
        case .servers: String(localized: "Servers")
        case .settings: String(localized: "Settings")
        }
    }

    /// One weight for all of them: the composite glyphs (`.macbook.and.iphone`, `server.rack`) have no filled variant, so outline is the one style every symbol has.
    var symbol: String {
        switch self {
        case .connect: "macbook.and.iphone"
        case .servers: "server.rack"
        case .settings: "gearshape"
        }
    }
}

struct HostPickerView: View {
    @Binding var acknowledgedFailure: String?

    @Environment(SessionModel.self) private var model
    @Environment(SSHModel.self) private var servers
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var screen: Screen = .connect

    @ViewBuilder
    var body: some View {
        if horizontalSizeClass == .regular {
            wideNavigation
        } else {
            compactNavigation
        }
    }

    private var compactNavigation: some View {
        compactTabs
            .tint(ColorPalette.accent)
            .preferredColorScheme(.dark)
            .onChange(of: servers.wantsFocus, initial: true, focusServers)
    }

    private var compactTabs: some View {
        TabView(selection: $screen) {
            ForEach(Screen.allCases) { item in
                content(for: item)
                    // The bar is hidden on the Servers tab's screen rather than on the tab view: applied there it is invisible but stays in the accessibility tree over the shell.
                    .toolbar(
                        item == .servers && servers.selectedTerminal != nil ? .hidden : .visible,
                        for: .tabBar
                    )
                    .tabItem { Label(item.title, systemImage: item.symbol) }
                    .tag(item)
            }
        }
        .onChange(of: screen, initial: true) { _, screen in
            switch screen {
            case .connect: Analytics.screen(.home)
            case .settings: Analytics.screen(.settings)
            case .servers: break
            }
        }
    }

    private var wideNavigation: some View {
        NavigationSplitView {
            List(Screen.allCases, selection: sidebarSelection) { item in
                Label(item.title, systemImage: item.symbol)
                    .tag(item)
            }
            .navigationTitle("Peering")
            .navigationSplitViewColumnWidth(min: 220, ideal: 250, max: 290)
            .scrollContentBackground(.hidden)
            .background(ColorPalette.backdrop)
        } detail: {
            content(for: screen)
        }
        .navigationSplitViewStyle(.balanced)
        .tint(ColorPalette.accent)
        .preferredColorScheme(.dark)
        .onChange(of: servers.wantsFocus, initial: true, focusServers)
    }

    private var sidebarSelection: Binding<Screen?> {
        Binding(
            get: { screen },
            set: { if let selected = $0 { screen = selected } }
        )
    }

    private func focusServers(_: Bool, _ wantsFocus: Bool) {
        // `initial: true`: a launch for "open a shell on prod" has the flag up before this view appears, so a plain onChange would wait for a change that never comes.
        guard wantsFocus else { return }
        screen = .servers
        // Cleared, or the tab would jump back here whenever the user tried to leave.
        servers.wantsFocus = false
    }

    @ViewBuilder
    private func content(for item: Screen) -> some View {
        switch item {
        case .connect: HomeTab(acknowledgedFailure: $acknowledgedFailure)
        case .servers: SSHTab()
        case .settings: SettingsTab()
        }
    }
}

// MARK: - The site

/// The Mac app is not in the App Store, so this download is the only address that reaches it, and the phone app is empty without it. Named once so it agrees with the site, listing and docs.
enum PeeringSite {
    static let download = URL(string: "https://getpeering.app/download")!

    /// Extensionless, matching ``download`` and what the App Store listing and receipts point at.
    static let privacy = URL(string: "https://getpeering.app/privacy")!
    static let terms = URL(string: "https://getpeering.app/terms")!
    static let source = URL(string: "https://github.com/DMQQ/peering")!
}

#if DEBUG
#Preview("Nothing paired, nothing nearby") {
    @Previewable @State var acknowledgedFailure: String?
    HostPickerView(acknowledgedFailure: $acknowledgedFailure)
        .previewEnvironment(.noMacs)
        .environment(SSHModel())
}

#Preview("Trusted Macs, none nearby") {
    @Previewable @State var acknowledgedFailure: String?
    HostPickerView(acknowledgedFailure: $acknowledgedFailure)
        .previewEnvironment(.pairedMacsAway)
        .environment(SSHModel())
}

#Preview("Nearby, one Mac listed") {
    @Previewable @State var acknowledgedFailure: String?
    HostPickerView(acknowledgedFailure: $acknowledgedFailure)
        .previewEnvironment(.macsNearby)
        .environment(SSHModel())
}

#Preview("Dial failed, relay unreachable") {
    @Previewable @State var acknowledgedFailure: String?
    HostPickerView(acknowledgedFailure: $acknowledgedFailure)
        .previewEnvironment(.failed("The relay did not answer."))
        .environment(SSHModel())
}
#endif
