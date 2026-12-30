import PeeringKit
import SwiftUI

/// Over a picture that may be frozen on its last frame or not there yet, from the first stall, drop or reopening of the app until the Mac answers again, through a move onto the relay or a redial. Takes every touch so nothing is typed or clicked into a picture the Mac no longer shows.
struct ReconnectingCard: View {
    let stage: LinkRecoveryIndicator.Stage
    let hostName: String?
    /// The last attempt's reason, shown between attempts in place of the stage's own wording.
    let failure: String?
    /// Redials made so far in this episode; 0 while the link is only stalled or moving.
    let attempt: Int
    let nextAttemptAt: Date?
    var reached: ReconnectChecklist.Reached = .nothingYet
    var origin: ReconnectChecklist.Origin = .dropped
    let retry: () -> Void
    let disconnect: () -> Void

    /// The Mac's wallpaper as last sent, so the screen the connection is coming back to is the one shown.
    var wallpaper: WallpaperStore.Prepared?

    @State private var room = StageRoom()
    @State private var pictureWaitNote: String?

    /// Below this the next redial is as good as a Retry, so none is offered.
    private static let retryWorthOffering: TimeInterval = 2

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let wait = nextAttemptAt.map { $0.timeIntervalSince(context.date) } ?? 0
            let offersRetry = wait >= Self.retryWorthOffering
            ZStack {
                // Opaque and over the whole picture: it is stale, and the stage says so better than a frozen frame behind glass.
                Color.black.ignoresSafeArea()
                ConnectingStage(wallpaper: wallpaper, screenDim: 0.3, bottomReserve: room.bottomReserve, topReserve: room.topReserve) {
                    ConnectProgressMark(stage: reached.markStage, isComplete: reached == .recovered, diameter: ConnectingStage<EmptyView>.markDiameter)
                }
                LinkStageText(
                    title: title,
                    detail: offersRetry ? String(localized: "Trying again in \(Int(wait.rounded(.up))) s.") : (failure ?? pictureWaitNote ?? detail),
                    isBesideStage: true, room: $room
                ) {
                    ReconnectingSteps(checklist: ReconnectChecklist(stage: stage, reached: reached, origin: origin), attempt: attempt)
                } buttons: {
                    buttons(offersRetry: offersRetry).opacity(reached == .recovered ? 0 : 1)
                }
            }
            .contentShape(Rectangle())
            .animation(Motion.tap, value: offersRetry)
        }
        // A keyboard must never squeeze this screen: under one the Mac shrank to nothing and Disconnect was covered. The other insets for the reason ``ConnectingSequence`` gives.
        .ignoresSafeArea()
        .notesLongPictureWait(reached == .ready, note: $pictureWaitNote)
        .logsLoader("reconnect", step: reached.markStage, hasWallpaper: wallpaper != nil)
    }

    private func buttons(offersRetry: Bool) -> some View {
        HStack(spacing: 10) {
            Button(action: disconnect) {
                DisconnectLabel()
            }
            .buttonStyle(RailButtonStyle(scale: 0.96, haptic: true))
            if offersRetry {
                Button(action: retry) {
                    Label("Retry now", systemImage: "arrow.clockwise")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(ColorPalette.accent, in: Capsule())
                }
                .buttonStyle(RailButtonStyle(scale: 0.96, haptic: true))
                .transition(.opacity)
            }
        }
    }

    private var title: String {
        let isReopening = origin == .reopened
        if reached == .recovered { return isReopening ? String(localized: "Connected") : String(localized: "Reconnected") }
        guard let hostName else { return isReopening ? String(localized: "Opening your Mac…") : String(localized: "Reconnecting") }
        return isReopening ? String(localized: "Opening \(hostName)") : String(localized: "Reconnecting to \(hostName)")
    }

    private var detail: String {
        switch stage {
        case .movingToRelay:
            String(localized: "This network stopped reaching the Mac. Moving the session to Relay.")
        case .waitingForMac:
            String(localized: "Waiting for the Mac to answer. What you see may be out of date, so input is held.")
        case .redialling where origin == .reopened:
            String(localized: "Picking up where you left off.")
        case .redialling(_, let overRelay):
            switch overRelay {
            case true?: String(localized: "Connecting again over Relay.")
            case false?: String(localized: "Connecting again on this network.")
            case nil: String(localized: "Connecting again.")
            }
        }
    }
}

#if DEBUG
/// The card with nothing wired to its buttons, in `stage`.
private func previewCard(
    _ stage: LinkRecoveryIndicator.Stage, hostName: String? = PreviewMacs.studio.name, failure: String? = nil,
    attempt: Int = 1, nextAttemptAt: Date? = nil
) -> some View {
    ReconnectingCard(
        stage: stage, hostName: hostName, failure: failure, attempt: attempt,
        nextAttemptAt: nextAttemptAt, retry: {}, disconnect: {}
    )
    .padding()
    .background(ColorPalette.backdrop)
}

#Preview("Moving to relay") {
    previewCard(.movingToRelay)
}

#Preview("Waiting for the Mac") {
    previewCard(.waitingForMac)
}

#Preview("Redialling, first attempt") {
    previewCard(.redialling(attempt: 1, overRelay: false))
}

#Preview("Redialling over relay, third attempt, retry offered") {
    previewCard(.redialling(attempt: 3, overRelay: true), attempt: 3, nextAttemptAt: .now.addingTimeInterval(8))
}

#Preview("Redialling after a failure") {
    previewCard(
        .redialling(attempt: 2, overRelay: nil), failure: "The Mac did not answer in time.",
        attempt: 2, nextAttemptAt: .now.addingTimeInterval(4)
    )
}

#Preview("Redialling, no Mac name") {
    previewCard(.redialling(attempt: 2, overRelay: nil), hostName: nil, attempt: 2)
}
#endif

private extension ReconnectChecklist.Reached {
    /// The same mark the connecting screen draws, fed the step this redial has reached: the two screens show one Mac, so they must not animate it two ways.
    var markStage: Int {
        switch self {
        case .nothingYet: 0
        case .handshake: 1
        case .ready, .recovered: 2
        }
    }
}
