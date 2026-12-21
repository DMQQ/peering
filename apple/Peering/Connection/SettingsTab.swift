import PeeringKit
import MessageUI
import RemoteCore
import SSHCore
import SwiftUI
import UIKit

// MARK: - Settings Tab

struct SettingsTab: View {
    @Environment(SessionModel.self) var model
    @AppStorage(PreferenceKeys.requireBiometricUnlock) var requiresBiometricUnlock = false
    @AppStorage(PreferenceKeys.allowRelay) var allowsRelay = true
    @AppStorage(PreferenceKeys.analyticsEnabled) var analyticsEnabled = true
    @AppStorage(PreferenceKeys.pipAutoStart) var pipAutoStart = true
    @AppStorage(PreferenceKeys.showsPingInPill) var showsPingInPill = false
    @AppStorage(PreferenceKeys.showsVideoStatsInPill) var showsVideoStatsInPill = false
    @AppStorage(PreferenceKeys.liveActivities) var liveActivitiesEnabled = true
    @AppStorage(PreferenceKeys.agentDecisionsOnly) var agentDecisionsOnly = false
    @AppStorage(PreferenceKeys.asksSessionModeOnConnect) var asksSessionModeOnConnect = false
    @AppStorage(PreferenceKeys.hasSeenWelcome) var hasSeenWelcome = false
    @AppStorage(PreferenceKeys.hidesPanelAfterSelect) var hidesPanelAfterSelect = true
    @AppStorage(PreferenceKeys.opensKeyboardForTextFields) var opensKeyboardForTextFields = true
    @AppStorage(PreferenceKeys.zoomsToTextFields) var zoomsToTextFields = true
    @AppStorage(PreferenceKeys.suggestsActions) var suggestsActions = true
    @AppStorage(PreferenceKeys.interactionMode) var interactionMode: InteractionMode = .control
    @AppStorage(PreferenceKeys.scalesToFill) var scalesToFill = false
    @AppStorage(PreferenceKeys.macCaptureResolution) var macResolutionChoice = "full"
    @AppStorage(PreferenceKeys.macCaptureFrameRate) var macFrameRateChoice = 60
    @AppStorage(PreferenceKeys.macScreenScale) var macScreenScaleChoice = 0
    @AppStorage(PreferenceKeys.macCaptureCodec) var macCodecChoice = "hevc"
    @AppStorage(PreferenceKeys.streamQuality) var streamQuality: SessionModel.StreamQuality = .auto
    @State var deviceNameDraft = ""
    @State var showingMailComposer = false
    @State var copiedAISetup = false
    @State var showsRedeemAlert = false
    @State var redeemDraft = ""
    @State var redeemFailure: String?
    @FocusState var deviceNameFocused: Bool
    @Environment(\.openURL) var openURL

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackdrop()
                ScrollView {
                    // Lazy: building all sixteen sections on the first open held the main thread for over a second.
                    LazyVStack(alignment: .leading, spacing: 30) {
                        deviceSection
                        controlsSection
                        qualitySection
                        macHostSection
                        remoteAccessSection
                        inviteSection
                        securitySection
                        pipSection
                        homeScreenWidgetSection
                        liveActivitySection
                        notificationsSection
                        if !model.pairedHostIDs.isEmpty { trustedMacsSection }
                        if model.pinsNeedReset { damagedPairingsSection }
                        identitySection
#if DEBUG
                        developerSection
#endif
                        helpSection
                        aboutSection
                    }
                    .adaptiveContentColumn()
                    .padding(.horizontal, 18)
                    .padding(.top, 4)
                    .padding(.bottom, 36)
                }
            }
            .navigationTitle(String(localized: "Settings"))
            .navigationBarTitleDisplayMode(.large)
            .onAppear {
                model.refreshPinRepairState()
                if !deviceNameFocused {
                    deviceNameDraft = model.device.name
                }
            }
            // The permission can change in iOS Settings, so the row reports it rather than offering a switch.
            .task { await model.refreshNotificationAuthorization() }
            .onChange(of: deviceNameFocused) { _, focused in
                if !focused { commitDeviceName() }
            }
        }
    }

    /// The reset button is gone on purpose: the relay counts free minutes against the client ID, so a fresh identity handed out a fresh free allowance. Do not put it back.

}

// MARK: - Home Screen Widget Preview

#if DEBUG
#Preview("Two trusted Macs") {
    SettingsTab()
        .previewEnvironment(.pairedMacsAway)
}

#Preview("Nothing paired") {
    SettingsTab()
        .previewEnvironment(.noMacs)
}
#endif
