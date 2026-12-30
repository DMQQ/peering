import PeeringKit
import RemoteCore
import SSHCore
import SwiftUI
import UIKit


// MARK: - Home Tab

struct HomeTab: View {
    @Environment(SessionModel.self) var model
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    @Environment(\.dynamicTypeSize) var typeSize
    @State var cardFrames: [String: CGRect] = [:]
    @State var macFrames: [String: CGRect] = [:]
    @State var isSearchingAgain = false
    @State var markZoom: CGFloat = HomeTab.restingReveal
    @State var titleReveal: CGFloat = HomeTab.restingReveal
    @State var heroTravel: CGFloat = HomeTab.restingReveal
    @State var heroRise: CGFloat = HomeTab.restingReveal
    @State var nameWidth: CGFloat = 0
    @State var taglineWidth: CGFloat = 0
    @State var sectionsVisible = HomeTab.entranceHasPlayed
    @State var entranceStarted = false
    /// Whether the entrance has played this launch: the tab is rebuilt on return from a session, and the animation is for opening the app.
    static var entranceHasPlayed = false
    /// Where a rebuilt tab starts: at rest, since setting it on appear animated the header under the closing screen.
    private static var restingReveal: CGFloat { entranceHasPlayed ? 1 : 0 }
    @State var forgetTarget: String?
    @State var renameTarget: String?
    @State var renameDraft = ""
    @State var pictureTarget: String?

    @Binding var acknowledgedFailure: String?

    @AppStorage(PreferenceKeys.requireBiometricUnlock) var requiresBiometricUnlock = false
    @AppStorage(PreferenceKeys.hasSeenTourConnect) var hasSeenTourConnect = false

    private var contentMaxWidth: CGFloat {
        horizontalSizeClass == .regular ? AdaptiveLayout.wideContentMaxWidth : AdaptiveLayout.contentMaxWidth
    }

    /// Twenty seconds: the answer only changes when a Mac starts or stops.
    private static let presenceInterval: Duration = .seconds(20)

    var body: some View {
        @Bindable var model = model
        return NavigationStack {
            ZStack {
                AppBackdrop()

                GeometryReader { geometry in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            // Capped as `.adaptiveContentColumn()` caps the column: on an iPad `geometry` is the full detail pane, and centring against that pushed the header's opening position off to one side.
                            header(viewport: CGSize(
                                width: min(geometry.size.width, contentMaxWidth),
                                height: geometry.size.height
                            ))
                            .connectEntrance(visible: sectionsVisible, reduceMotion: reduceMotion)

                            noticeCards
                                .connectEntrance(
                                    visible: sectionsVisible,
                                    reduceMotion: reduceMotion
                                )

                            // Not with a Mac found nearby: it already runs Peering, and the card says to install it.
                            if model.pairedHostIDs.isEmpty, model.hosts.isEmpty {
                                firstPairingCard
                                    .connectEntrance(
                                        visible: sectionsVisible,
                                        reduceMotion: reduceMotion
                                    )
                                    .tourAnchor(.connectFirstPairing)
                            }

                            connectionsSection
                                .connectEntrance(
                                    visible: sectionsVisible,
                                    reduceMotion: reduceMotion
                                )
                            securityCard
                                .connectEntrance(
                                    visible: sectionsVisible,
                                    reduceMotion: reduceMotion
                                )
                        }
                        .adaptiveContentColumn()
                        .padding(.horizontal, Hero.inset)
                        .padding(.bottom, 36)
                    }
                    .scrollDisabled(!sectionsVisible)
                }
                .onAppear(perform: runEntrance)
            }
            // On the stack but inside the NavigationStack: the steps' frames are read from cards in this stack, and a preference does not travel out through a navigation container.
            .firstRunTours(dueConnectTours) { $0.markSeen() }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { model.isAddingMac = true } label: {
                        Image(systemName: "plus")
                            .foregroundStyle(ColorPalette.ink)
                    }
                    .accessibilityLabel("Add a Mac")
                }
            }
            // Polled from the tab, not the model: `.task` is cancelled when the view goes away, so the relay is asked only while the answer is on screen.
            .task {
                while !Task.isCancelled {
                    await model.refreshRelayPresence()
                    try? await Task.sleep(for: Self.presenceInterval)
                }
            }
            .alert("Forget this Mac?", isPresented: Binding(
                get: { forgetTarget != nil },
                set: { if !$0 { forgetTarget = nil } }
            )) {
                Button("Forget", role: .destructive) {
                    if let id = forgetTarget { model.forget(hostID: id) }
                    forgetTarget = nil
                }
                Button("Cancel", role: .cancel) { forgetTarget = nil }
            } message: {
                Text("Everything kept here about this Mac is deleted. A Mac with the latest Peering also unpairs this device, stops its terminals and agents, and deletes its chats and routines.")
            }
            .alert("Rename this Mac", isPresented: Binding(
                get: { renameTarget != nil },
                set: { if !$0 { renameTarget = nil } }
            )) {
                TextField("Name", text: $renameDraft)
                Button("Save") {
                    if let id = renameTarget { model.rename(hostID: id, to: renameDraft) }
                    renameTarget = nil
                }
                Button("Cancel", role: .cancel) { renameTarget = nil }
            } message: {
                Text("The new name is only used on this device. The Mac keeps its own name.")
            }
            .sheet(isPresented: Binding(get: { pictureTarget != nil }, set: { if !$0 { pictureTarget = nil } })) {
                if let pictureTarget { ComputerPictureSheet(hostID: pictureTarget).formSheetBackground() }
            }
        }
    }

}

#if DEBUG
#Preview("Home tab, nothing paired") {
    @Previewable @State var acknowledgedFailure: String?
    HomeTab(acknowledgedFailure: $acknowledgedFailure)
        .previewEnvironment(.noMacs)
}

#Preview("Home tab, Mac nearby") {
    @Previewable @State var acknowledgedFailure: String?
    HomeTab(acknowledgedFailure: $acknowledgedFailure)
        .previewEnvironment(.macsNearby)
}
#endif
