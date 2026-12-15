import PeeringKit
import RemoteCore
import SwiftUI
import os

private let sequenceLog = Logger(subsystem: "pl.dmq.peering", category: "connecting-screen")

struct ConnectingTrigger: Equatable {
    let phase: ClientSession.Phase
    let isDialling: Bool
    let isReturningFromBackground: Bool
}

extension SessionSurface {
    var connectingTrigger: ConnectingTrigger {
        ConnectingTrigger(phase: model.phase, isDialling: model.isDialling, isReturningFromBackground: model.connectingCover.isReturningFromBackground)
    }

    var connectStage: Int {
        switch model.phase {
        case .connecting: 0
        case .handshaking: 1
        case .ready: PictureArrival.hasArrived(framesNow: model.frameArrived, framesAtStart: framesAtSequenceStart) ? 3 : 2
        default: 0
        }
    }

    /// A cold launch putting the last Mac back, or a return to the app after iOS closed the session: a connect from the
    /// list is told by ``ConnectingView``, which covers this screen, and a drop in use has the reconnecting card.
    func updateConnectingSequence() {
        let isColdLaunchRestore = model.activeSession?.isComingBack == true && !model.isResumingAfterDrop
        let isRestore = isColdLaunchRestore || model.connectingCover.isReturningFromBackground
        switch model.phase {
        case .ready:
            model.connectingCover.isReturningFromBackground = false
            // A relaunch can reach ready before this screen is up, or pass the dialling phases between two looks, and then
            // nothing had shown the sequence: the screen opened on a spinner over black while the first picture was on its way.
            // No picture yet this launch means nothing is on screen to keep: a relaunch whose flags did not say so (seen
            // on device) otherwise opened on a spinner. Also under the list's own connecting screen: it goes away at ready,
            // and a first pairing then sat on a faint spinner until the first frame, with no sign of what was happening.
            let isFirstPictureOfLaunch = model.frameArrived == 0
            guard !showsConnectingSequence, framesAtSequenceStart == nil else { break }
            if isColdLaunchRestore || isFirstPictureOfLaunch {
                beginSequence(phase: "ready")
            } else {
                sequenceLog.notice("""
                    restore sequence not shown at ready: coming back \(model.activeSession?.isComingBack == true), \
                    resuming after drop \(model.isResumingAfterDrop), restore \(isRestore), \
                    frames \(model.frameArrived)
                    """)
            }
        case .failed, .confirming:
            // A failed attempt that is being retried is the same wait: ending the sequence here handed the screen to the list's own connect animation halfway through.
            if showsConnectingSequence, model.isBeingPutBack || model.isDialling { break }
            model.connectingCover.isReturningFromBackground = false
            showsConnectingSequence = false
            framesAtSequenceStart = nil
        default:
            if wantsRestoreSequence, !showsConnectingSequence { beginSequenceUnlessQuick(phase: String(describing: model.phase)) }
            if !wantsRestoreSequence { hideSequenceUnlessItReturns() }
        }
    }

    private var wantsRestoreSequence: Bool {
        let isColdLaunchRestore = model.activeSession?.isComingBack == true && !model.isResumingAfterDrop
        let isRestore = isColdLaunchRestore || model.connectingCover.isReturningFromBackground
        return isRestore && (model.isDialling || model.phase == .connecting || model.phase == .handshaking)
    }

    /// A redial passes through states between dialling, connecting and handshaking that are none of those, and hiding on each made the loader show, vanish and show again on a return from the background. A pause, not a hide: only a state that is still not a connection after it ends the sequence.
    private func hideSequenceUnlessItReturns() {
        guard showsConnectingSequence else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            guard !wantsRestoreSequence, !model.phase.holdsSession, !model.isBeingPutBack, showsConnectingSequence else { return }
            showsConnectingSequence = false
            framesAtSequenceStart = nil
        }
    }

    /// A return from the background that is back within a moment needs no loader: the last picture is still up, and the sequence was playing its whole opening and finish over a connection already made. Only the first picture of a launch has nothing to show meanwhile.
    private func beginSequenceUnlessQuick(phase: String) {
        guard model.frameArrived > 0, model.activeSession?.isComingBack != true else {
            beginSequence(phase: phase)
            return
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            guard wantsRestoreSequence, !showsConnectingSequence, model.phase != .ready else { return }
            beginSequence(phase: phase)
        }
    }

    private func beginSequence(phase: String) {
        framesAtSequenceStart = model.frameArrived
        sequenceLog.notice("restore sequence shown at \(phase, privacy: .public), frames so far \(model.frameArrived)")
        loadRestoreWallpaper()
        showsConnectingSequence = true
    }

    /// Called when the sequence has played its finish, so the log shows it waited for this connection's picture.
    func endSequence() {
        sequenceLog.notice("restore sequence ended, frames \(model.frameArrived) against \(framesAtSequenceStart ?? -1) at its start")
        framesAtSequenceStart = nil
        withAnimation(Motion.settle) { showsConnectingSequence = false }
    }

    private func loadRestoreWallpaper() {
        guard let hostID = model.currentHostID else { return }
        if let cached = WallpaperStore.cached(hostID: hostID) { restoreWallpaper = cached; return }
        Task {
            let prepared = await WallpaperStore.loadPrepared(hostID: hostID)
            withAnimation(.easeOut(duration: 0.25)) { restoreWallpaper = prepared }
        }
    }
}
