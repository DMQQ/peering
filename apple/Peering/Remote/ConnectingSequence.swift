import PeeringKit
import SwiftUI
import UIKit

/// The Mac's own wallpaper, as it last sent it, with its name over it while the session loads; replaced by the
/// live picture rather than animated into it. A Mac that has never sent one gets the dark stage.
struct ConnectingSequence: View {
    /// 0 reaching the Mac, 1 securing, 2 waiting for the picture, 3 the picture has arrived.
    let reached: Int
    let hostName: String?
    var wallpaper: WallpaperStore.Prepared?
    /// A failure or a slow attempt, told on the same stage rather than on a screen of its own.
    var notice: ConnectingNotice?
    /// Nil leaves the screen without a way out while it connects. A failure brings its own.
    var disconnect: (() -> Void)?
    let finished: () -> Void
    /// Names this screen in the log.
    var logName = "session"

    @Environment(\.stageArrival) private var arrival
    @State private var isFinishing = false
    /// A brief light across the Mac's screen the moment the session is up.
    @State private var flash = 0.0
    @State private var room = StageRoom()
    @State private var pictureWaitNote: String?

    /// From the moment the session is up until the live picture takes over.
    static let longestFinish: TimeInterval = 0.85

    private var steps: some View {
        let checklist = ConnectChecklist(reached: isFinishing ? 3 : reached)
        return StepChecklist(rows: checklist.rows.map { StepChecklist.Row(title: title($0.step), state: $0.state) }, capacity: 3)
    }

    private func title(_ step: ConnectChecklist.Step) -> String {
        switch step {
        case .reachMac: String(localized: "Reaching the Mac")
        case .secure: String(localized: "Securing the connection")
        case .picture: String(localized: "Starting the picture")
        }
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea().opacity(arrival.isInCard ? 0 : 1)
            ConnectingStage(
                wallpaper: wallpaper, screenDim: isFinishing ? 0 : 0.3, flash: flash,
                bottomReserve: room.bottomReserve, topReserve: room.topReserve
            ) {
                screenMark
            }
            LinkStageText(title: hostName ?? String(localized: "Your Mac"), detail: detail, isBesideStage: true, room: $room) {
                if let notice, notice.isFailure { failureCard(notice) } else { steps }
            } buttons: {
                if let failure = notice?.failure {
                    failureButtons(failure)
                } else if let disconnect {
                    Button(action: disconnect) { DisconnectLabel() }
                        .buttonStyle(RailButtonStyle(scale: 0.96, haptic: true))
                        .opacity(isFinishing ? 0 : 1)
                }
            }
            .opacity(arrival.isInCard ? 0 : 1)
        }
        .animation(.easeInOut(duration: 0.3), value: reached)
        .animation(.easeOut(duration: 0.3), value: isFinishing)
        .animation(Motion.settle, value: notice)
        // The whole display, with the keyboard too: the layout adds the insets itself, and only the way in from a card had them removed, so Disconnect sat higher on every other way in.
        .ignoresSafeArea()
        .notesLongPictureWait(reached == 2 && !isFinishing, note: $pictureWaitNote)
        .task(id: reached) { await finishIfArrived() }
        .logsLoader(logName, step: reached, hasWallpaper: wallpaper != nil)
    }

    /// A failure has its own card. Past that, a long wait for the picture outranks "still trying": the Mac has answered by then.
    private var detail: String {
        if notice?.isFailure == true { return " " }
        return pictureWaitNote ?? notice?.text ?? " "
    }

    @ViewBuilder
    private var screenMark: some View {
        if notice?.isFailure == true, !isFinishing {
            ConnectingFailureMark()
        } else {
            ConnectProgressMark(stage: reached, isComplete: isFinishing, diameter: ConnectingStage<EmptyView>.markDiameter)
        }
    }

    /// Glass over any wallpaper, the reason in plain type beside a small mark: the message is the content.
    private func failureCard(_ notice: ConnectingNotice) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(ColorPalette.caution)
                .padding(.top, 1)
            Text(notice.text)
                .font(.subheadline)
                .foregroundStyle(.white)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .glassSurface(in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    /// Where Disconnect was, and laid out as the reconnecting screen's pair: the quiet way out first, the blue way on beside it.
    private func failureButtons(_ failure: ConnectingNotice.Failure) -> some View {
        HStack(spacing: 10) {
            Button(action: failure.dismiss) {
                Text("Dismiss")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .glassSurface(in: Capsule(), interactive: true)
                    .contentShape(Capsule())
            }
            .buttonStyle(RailButtonStyle(scale: 0.96))
            if let retry = failure.retry {
                Button(action: retry) {
                    Label("Retry", systemImage: "arrow.clockwise")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(ColorPalette.accent, in: Capsule())
                }
                .buttonStyle(RailButtonStyle(scale: 0.96, haptic: true))
            }
        }
    }

    private func finishIfArrived() async {
        guard reached >= 3, !isFinishing else { return }
        isFinishing = true
        // After the ring has closed and the check has begun, so the light lands on the finished mark.
        withAnimation(.easeOut(duration: 0.1).delay(0.3)) { flash = 0.35 }
        withAnimation(.easeOut(duration: 0.35).delay(0.4)) { flash = 0 }
        try? await Task.sleep(for: .seconds(Self.longestFinish))
        guard !Task.isCancelled else { return }
        finished()
    }
}

/// What the connecting stage says when the attempt is slow or has failed.
struct ConnectingNotice: Equatable {
    /// The ways on from a failed attempt.
    struct Failure {
        /// Dials the same Mac again. Nil where the same dial could only fail the same way.
        let retry: (() -> Void)?
        let dismiss: () -> Void
    }

    let text: String
    /// Nil for an attempt that is only slow: the stage's own Disconnect is its way out.
    var failure: Failure?

    var isFailure: Bool { failure != nil }

    static func == (lhs: ConnectingNotice, rhs: ConnectingNotice) -> Bool {
        lhs.text == rhs.text && lhs.isFailure == rhs.isFailure && (lhs.failure?.retry == nil) == (rhs.failure?.retry == nil)
    }
}
