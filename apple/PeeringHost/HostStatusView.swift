import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import PeeringKit
import RemoteCore
import SwiftUI

enum HostSection: String, CaseIterable, Identifiable {
    case overview
    case devices
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return String(localized: "Overview")
        case .devices: return String(localized: "Devices")
        case .settings: return "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .overview: return "rectangle.connected.to.line.below"
        case .devices: return "iphone.and.arrow.forward"
        case .settings: return "gearshape"
        }
    }
}

struct HostStatusView: View {
    @Environment(HostModel.self) var model
    @Environment(Updater.self) var updater
    @State var section: HostSection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(initialSection: HostSection = .overview) {
        _section = State(initialValue: initialSection)
    }

    @State var forgetDevice: (id: String, name: String)?
    @State var confirmsForgetAll = false
    @State var hoveredSection: HostSection?
    @AppStorage(PreferenceKeys.analyticsEnabled) var analyticsEnabled = true

    static let paneInset: CGFloat = 26
    /// The tone of a panel that waits on an answer, the phone's own value.
    static let answerTone = HostPalette.accent.opacity(0.22)

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 240, ideal: 260, max: 320)
        } detail: {
            ZStack {
                HostPalette.backdrop.ignoresSafeArea()
                HostPalette.stageLight.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        // Above the pane like the pairing request: while it is up this Mac turns every phone away, whichever section is open.
                        if let card = model.pairedDevices.card {
                            PairedDevicesUnreadableCard(card: card) { model.resetPairedDevices() }
                                .task(id: card) { await model.rereadPairedDevicesUntilSettled() }
                        }

                        // Above the pane: a pairing request needs an answer, and burying it leaves a phone waiting on nobody.
                        if model.pairing != nil || model.lastOutcome != nil {
                            pairingSection
                        }

                        pane
                            .id(section)
                            .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 10)))
                    }
                    .padding(.horizontal, Self.paneInset)
                    .padding(.top, 22)
                    .padding(.bottom, 28)
                    // The pane is only as wide as its widest row and a scroll view centres it, so pin leading.
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        // The sidebar and titlebar default to a material over the window background; filling behind the split view and pinning the toolbar leaves nothing drawing its own grey.
        .background(HostPalette.backdrop)
        .toolbarBackground(HostPalette.backdrop, for: .windowToolbar)
        // Ink, not the accent: a window-wide tint paints every system button blue, including destructive ones, and drowns the one blue that means something.
        .tint(HostPalette.controlTint)
        // The ideal is load-bearing: windowResizability(.contentSize) sizes the window to what content asks for, and a minimum alone gave a 900 wide window despite defaultSize 1200.
        .frame(minWidth: 900, idealWidth: 980, minHeight: 620, idealHeight: 760)
        .task { model.start() }
        .pairingApprovalSheet(model.pairing) { model.resolvePairing(approved: $0) }
        // A statement and two actions, not a question: a yes/no title made the right answer the button that did the opposite. Let it sleep is the default because a wrong answer costs one reconnect.
        .alert(
            "This Mac is being kept awake and nothing is connected",
            isPresented: Binding(
                get: { model.sleepPrevention.asksToReleaseKeepAwake },
                set: { if !$0 { model.sleepPrevention.dismissReleasePrompt() } }
            )
        ) {
            Button("Let it sleep") {
                Task { await model.sleepPrevention.releaseKeepAwakeNow() }
            }
            .keyboardShortcut(.defaultAction)

            Button("Keep it awake") { model.sleepPrevention.dismissReleasePrompt() }
        } message: {
            Text("Sleeping is the one you forget, so it is the default. Let it sleep and this Mac goes back to sleeping on its own; the switches in Settings stay exactly where you left them, and connecting again puts it all back. Keep it awake and nothing changes.")
        }
        .confirmationDialog(
            "Forget \(forgetDevice?.name ?? "this iPhone")?",
            isPresented: Binding(
                get: { forgetDevice != nil },
                set: { if !$0 { forgetDevice = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Forget", role: .destructive) {
                guard let target = forgetDevice else { return }
                model.unpair(clientID: target.id)
                forgetDevice = nil
            }
            Button("Cancel", role: .cancel) { forgetDevice = nil }
        } message: {
            Text("Its terminals and agents on this Mac stop, and its chats and routines are deleted. It must pair again before it can control this Mac.")
        }
        .confirmationDialog("Forget all devices?", isPresented: $confirmsForgetAll, titleVisibility: .visible) {
            Button("Forget all", role: .destructive) { model.unpairAll() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Their terminals and agents on this Mac stop, and their chats and routines are deleted. Each must pair again before it can control this Mac.")
        }
    }

    // MARK: - Status

    // MARK: - Sidebar

    @ViewBuilder
    var pane: some View {
        switch section {
        case .overview:
            overviewSection
        case .devices:
            devicesSection
        case .settings:
            settingsSection
        }
    }

    // MARK: - Connect

    func sectionHeading(_ title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(HostDisplayFont.display(17))
                .tracking(-0.2)
            Text(detail).font(.caption).foregroundStyle(HostPalette.muted)
        }
    }

    // MARK: - Helpers

    /// Connected outranks listening: Ready for iPhone is true whether or not a client is attached.
    var statusColor: Color {
        if !model.connectedClients.isEmpty { return HostPalette.success }
        switch model.status {
        case .listening: return HostPalette.accent
        case .starting: return HostPalette.faint
        case .idle: return HostPalette.faint
        case .failed: return HostPalette.danger
        }
    }

    var statusText: String {
        if let client = model.connectedClients.first {
            let others = model.connectedClients.count - 1
            return others > 0 ? String(localized: "Connected: \(client.name) +\(others)") : String(localized: "Connected: \(client.name)")
        }
        switch model.status {
        case .idle: return String(localized: "Not hosting")
        case .starting: return String(localized: "Starting…")
        case .listening: return String(localized: "Waiting for a device")
        case .failed(let message): return String(localized: "Error: \(message)")
        }
    }

    /// The oldest client is the session.
    var connectedClient: ConnectedClient? {
        model.connectedClients.min { $0.since < $1.since }
    }

    func formatted(_ code: String) -> String { formattedPairingCode(code) }

    func qrCode(encoding payload: String) -> NSImage? { qrCodeImage(encoding: payload) }
}

/// Without pixel dimensions: the stream size follows the source, which the phone chooses, so a number would be wrong for every other source.
extension CaptureResolution {
    var title: String {
        switch self {
        case .full: return String(localized: "Full")
        case .threeQuarters: return "3/4"
        case .half: return String(localized: "Half")
        }
    }
}

extension CaptureFrameRate {
    var title: String {
        switch self {
        case .thirty: return String(localized: "30 fps")
        case .sixty: return String(localized: "60 fps")
        }
    }
}

extension View {
    /// A panel that needs an answer, so its tone is the state blue. A fill and no edge: an accent ring read as a promotional banner.
    func priorityPanel() -> some View {
        padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(HostStatusView.answerTone, in: RoundedRectangle(cornerRadius: HostPalette.panelRadius, style: .continuous))
    }
}

#Preview {
    HostStatusView()
        .environment(HostModel())
        .environment(Updater())
}
