import PeeringKit
import RemoteCore
import SwiftUI

/// Everything between the tour and a first picture as one screen that moves down its own list: install, open, choose a Mac, enter the code, approve. The Mac appears in step three the moment it is found, and the code and the approval happen in the same column rather than on another screen.
struct FirstConnectionScreen: View {
    /// True for the beat after the Mac approves, before the picture: every step shows done and the heading says so.
    var isConnected = false
    /// The beat after that, when the picture has not arrived yet: said out loud so the wait does not read as a hang.
    var waitsForPicture = false
    var onSkip: () -> Void

    @Environment(SessionModel.self) var model
    @State var addressCopied = false
    @State private var submitted: PairingSubmission?
    @State private var deadline: Date?
    @State var showsManualConnection = false
    @State var showsScanner = false
    @State private var scanNote: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var arrived = false
    /// How many of the first two steps have been ticked. The Mac being visible on the network is what proves both, so they are ticked one after the other when it appears: all at once, they read as steps that were never asked.
    @State private var ticked = 0

    var found: [DiscoveredHost] { model.hosts }
    private var hostName: String { model.shownHostName ?? String(localized: "your Mac") }

    private enum Stage { case choosing, connecting, code(String), approving, connected }

    private var stage: Stage {
        if isConnected { return .connected }
        switch model.phase {
        case .connecting, .handshaking: return .connecting
        case .confirming(let code): return submitted == nil ? .code(code) : .approving
        default: return .choosing
        }
    }

    var body: some View {
        ZStack {
            ColorPalette.backdrop.ignoresSafeArea()
            TopGlow()

            PairingLayout(currentStep: currentStep) {
                header.appearing(arrived, index: 0, reduceMotion: reduceMotion)
            } steps: {
                steps
            } footer: {
                footer
            }
        }
        .preferredColorScheme(.dark)
        .animation(Motion.settle, value: model.phase)
        .animation(Motion.settle, value: submitted == nil)
        .task {
            model.startBrowsing()
            try? await Task.sleep(for: .milliseconds(60))
            arrived = true
        }
        .task(id: found.isEmpty) { await tick(found: !found.isEmpty) }
        .sensoryFeedback(.selection, trigger: ticked)
        .onChange(of: model.phase, initial: true) { _, phase in
            guard case .confirming = phase else { return (submitted, deadline) = (nil, nil) }
            deadline = deadline ?? PairingCountdown.startingDeadline()
        }
        .onChange(of: submitted != nil) { _, entered in
            if entered { deadline = PairingCountdown.deadlineAfterEntry(deadline) }
        }
        .sheet(isPresented: $showsManualConnection) { ManualConnectionSheet().formSheetBackground() }
        .sheet(isPresented: $showsScanner) { scanner }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(isConnected ? "Paired with “\(hostName)”" : "Connect your first Mac")
                .font(DisplayFont.display(32))
                .tracking(-1)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
            Text(isConnected
                 ? (waitsForPicture ? "Waiting for the picture to arrive…" : "Opening your Mac…")
                 : "Peering needs a small app running on your Mac. It takes a minute, and you only do it once.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var currentStep: Int {
        switch stage {
        case .choosing: ticked >= 2 ? 3 : 1
        case .connecting: 3
        case .code: 4
        case .approving, .connected: 5
        }
    }

    // MARK: - Steps

    private var steps: some View {
        let shownTicked = isIdle ? ticked : 2
        return VStack(alignment: .leading, spacing: 0) {
            GuideStepRow(number: 1, state: shownTicked >= 1 ? .done : .current, title: String(localized: "Install Peering on your Mac")) {
                if shownTicked < 1 {
                    Text("This is the app that shares the screen. The iPhone only shows it and sends your input back.").stepDetail()
                    installLink
                }
            }
            .appearing(arrived, index: 1, reduceMotion: reduceMotion)
            .id(1)
            GuideStepRow(number: 2, state: shownTicked >= 2 ? .done : .current, title: String(localized: "Open it, on the same Wi-Fi")) {
                if shownTicked < 2 { Text("Keep the Mac awake and on the network this iPhone is on.").stepDetail() }
            }
            .appearing(arrived, index: 2, reduceMotion: reduceMotion)
            .id(2)
            GuideStepRow(number: 3, state: chooseState, title: String(localized: "Choose your Mac")) { chooseContent }
                .appearing(arrived, index: 3, reduceMotion: reduceMotion)
            .id(3)
            GuideStepRow(number: 4, state: codeState, title: String(localized: "Enter the code")) { codeContent }
                .appearing(arrived, index: 4, reduceMotion: reduceMotion)
            .id(4)
            GuideStepRow(number: 5, state: approveState, title: approveTitle, isLast: true) {
                if let submitted {
                    PairingApproveDetail(kind: submitted, hostName: hostName)
                    PairingCountdown(deadline: deadline)
                }
            }
            .appearing(arrived, index: 5, reduceMotion: reduceMotion)
            .id(5)
        }
        .animation(reduceMotion ? nil : Motion.settle, value: ticked)
    }

    private func tick(found: Bool) async {
        guard found else { return ticked = 0 }
        // Waits out the entrance first, so the ticks are seen being made.
        try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 700))
        guard !Task.isCancelled else { return }
        ticked = 1
        try? await Task.sleep(for: .milliseconds(reduceMotion ? 0 : 450))
        guard !Task.isCancelled else { return }
        ticked = 2
    }

    private var chooseState: GuideStepState {
        switch stage {
        case .choosing: return ticked >= 2 ? .current : .pending
        case .connecting: return .current
        case .code, .approving, .connected: return .done
        }
    }

    private var codeState: GuideStepState {
        switch stage {
        case .code: return .current
        case .approving, .connected: return .done
        case .choosing, .connecting: return .pending
        }
    }

    private var approveState: GuideStepState {
        switch stage {
        case .approving: return .current
        case .connected: return .done
        default: return .pending
        }
    }

    private var approveTitle: String {
        submitted == .scanned ? String(localized: "Securing the pairing") : String(localized: "Approve on your Mac")
    }

    @ViewBuilder
    private var chooseContent: some View {
        switch stage {
        case .choosing:
            VStack(alignment: .leading, spacing: 10) {
                if model.localNetworkDenied {
                    LocalNetworkNotice()
                } else if found.isEmpty || ticked < 2 {
                    HStack(spacing: 10) {
                        ProgressView().tint(ColorPalette.ink)
                        Text("Looking for your Mac…").stepDetail()
                    }
                } else {
                    macList.transition(.opacity.combined(with: .offset(y: 8)))
                }
                if case .failed(let message) = model.phase {
                    Text(HostWireText.localized(message)).font(.caption).foregroundStyle(ColorPalette.danger).fixedSize(horizontal: false, vertical: true)
                }
                alternatives
            }
        case .connecting:
            HStack(spacing: 10) {
                ProgressView().tint(ColorPalette.ink)
                Text("Connecting to “\(hostName)”…").stepDetail()
            }
        case .code, .approving, .connected:
            Text("Connected to “\(hostName)”. It is showing six digits.").stepDetail()
        }
    }

    @ViewBuilder
    private var codeContent: some View {
        switch stage {
        case .code(let code): PairingCodeEntry(code: code, hostName: hostName, submitted: $submitted, deadline: deadline)
        case .approving, .connected: Text("Code entered.").stepDetail()
        case .choosing, .connecting: EmptyView()
        }
    }

    // MARK: - Pieces

    /// The camera is the sheet's whole content, so it is running the moment the sheet is up. A Mac's own QR carries its ID, which is all this step needs: the Mac then asks for the code like any other.
    private var scanner: some View {
        NavigationStack {
            PairingCodeScanner { payload in
                guard let hostID = try? PairingPayload.hostID(from: payload) else {
                    scanNote = String(localized: "That is not a Mac's code. Scan the QR code in the sidebar of the Peering app on your Mac.")
                    return false
                }
                scanNote = nil
                showsScanner = false
                model.openHostLink(hostID: hostID)
                return true
            }
            .overlay(alignment: .bottom) {
                if let scanNote {
                    Text(scanNote)
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(.regularMaterial, in: Capsule())
                        .padding(.horizontal, 24)
                        .padding(.bottom, 28)
                }
            }
            .ignoresSafeArea()
            .navigationTitle("Scan your Mac")
            .navigationBarTitleDisplayMode(.inline)
            .sheetToolbar(onCancel: { showsScanner = false })
        }
        .presentationDetents([.medium, .large])
    }

    @ViewBuilder
    private var footer: some View {
        if !isConnected {
            VStack(spacing: 0) {
                if isIdle { AISetupLink() }
                footerButton
            }
        }
    }

    private var footerButton: some View {
        Button(isIdle ? "I'll do this later" : "Cancel pairing") {
            guard !isIdle else { return onSkip() }
            if case .confirming = model.phase {
                model.confirmPairing(accepted: false)
            } else {
                model.disconnect()
            }
        }
        .font(.footnote.weight(.medium))
        .foregroundStyle(.secondary)
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, minHeight: 44)
        .padding(.bottom, 8)
    }

    private var isIdle: Bool { if case .choosing = stage { return true } else { return false } }
}

private extension View {
    /// Each piece rises into place a beat after the one above it.
    func appearing(_ arrived: Bool, index: Int, reduceMotion: Bool) -> some View {
        opacity(arrived ? 1 : 0)
            .offset(y: arrived || reduceMotion ? 0 : 16)
            .animation(reduceMotion ? nil : Motion.arrive.delay(0.06 * Double(index)), value: arrived)
    }
}

#if DEBUG
#Preview("Choosing, a Mac nearby") {
    FirstConnectionScreen(onSkip: {})
        .previewEnvironment(.macsNearby)
}

#Preview("Connecting") {
    FirstConnectionScreen(onSkip: {})
        .previewEnvironment(.connecting(.lan))
}

#Preview("Connected") {
    FirstConnectionScreen(isConnected: true, onSkip: {})
        .previewEnvironment(.connected(.lan))
}
#endif
