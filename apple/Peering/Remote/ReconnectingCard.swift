import PeeringKit
import SwiftUI

/// Over a picture that may be frozen on its last frame, from the first stall until the Mac answers again, through a move onto the relay or a redial. Takes every touch so nothing is typed or clicked into a picture the Mac no longer shows.
struct ReconnectingCard: View {
    let stage: LinkRecoveryIndicator.Stage
    let hostName: String?
    /// The last attempt's reason, shown between attempts in place of the stage's own wording.
    let failure: String?
    /// Redials made so far in this episode; 0 while the link is only stalled or moving.
    let attempt: Int
    let nextAttemptAt: Date?
    var reached: ReconnectChecklist.Reached = .nothingYet
    let retry: () -> Void
    let disconnect: () -> Void

    /// The Mac's wallpaper as last sent, so the screen the connection is coming back to is the one shown.
    var wallpaper: WallpaperStore.Prepared?

    /// Below this the next redial is as good as a Retry, so none is offered.
    private static let retryWorthOffering: TimeInterval = 2

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let wait = nextAttemptAt.map { $0.timeIntervalSince(context.date) } ?? 0
            let offersRetry = wait >= Self.retryWorthOffering
            ZStack {
                // Opaque and over the whole picture: it is stale, and the stage says so better than a frozen frame behind glass.
                Color.black.ignoresSafeArea()
                ConnectingStage(
                    wallpaper: wallpaper, screenDim: 0.3,
                    bottomReserve: ConnectingStage<EmptyView>.textBottom, topReserve: ConnectingStage<EmptyView>.textTop
                ) { ConnectProgressMark(stage: reached.markStage, isComplete: reached == .recovered, diameter: 58) }
                VStack(spacing: 0) {
                    Text(title)
                        .font(DisplayFont.display(28))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.top, 64)
                        .contentTransition(.opacity)
                        .animation(.easeInOut(duration: 0.3), value: title)
                    // Under the name, where it is read first; a fixed two-line slot so nothing below it moves when the wording changes.
                    Text(offersRetry ? String(localized: "Trying again in \(Int(wait.rounded(.up))) s.") : (failure ?? detail))
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.75))
                        .multilineTextAlignment(.center)
                        .lineLimit(2, reservesSpace: true)
                        .contentTransition(.opacity)
                        .padding(.top, 8)
                    Spacer(minLength: 0)
                    details(offersRetry: offersRetry)
                        .frame(height: ConnectingStage<EmptyView>.textBottom - ConnectingStage<EmptyView>.bottomInset)
                        .padding(.bottom, ConnectingStage<EmptyView>.bottomInset)
                }
                .padding(.horizontal, 28)
                .shadow(color: .black.opacity(0.45), radius: 10, y: 2)
            }
            .contentShape(Rectangle())
            .animation(Motion.tap, value: offersRetry)
        }
    }

    /// A fixed block: the steps start at the same place however many there are, and the buttons rest on the bottom edge, so nothing above them shifts when the stage changes.
    private func details(offersRetry: Bool) -> some View {
        VStack(spacing: 10) {
            ReconnectingSteps(checklist: ReconnectChecklist(stage: stage, reached: reached), attempt: attempt)
                .frame(maxWidth: 340)
            Spacer(minLength: 0)
            buttons(offersRetry: offersRetry).opacity(reached == .recovered ? 0 : 1)
        }
    }

    private func buttons(offersRetry: Bool) -> some View {
        HStack(spacing: 10) {
            Button(action: disconnect) {
                DisconnectLabel(systemImage: "xmark")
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
        .frame(maxWidth: 340)
    }

    private var title: String {
        if reached == .recovered { return String(localized: "Reconnected") }
        guard let hostName else { return String(localized: "Reconnecting") }
        return String(localized: "Reconnecting to \(hostName)")
    }

    private var detail: String {
        switch stage {
        case .movingToRelay:
            String(localized: "This network stopped reaching the Mac. Moving the session to Relay.")
        case .waitingForMac:
            String(localized: "Waiting for the Mac to answer. What you see may be out of date, so input is held.")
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
