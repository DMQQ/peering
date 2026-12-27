import PeeringKit
import RemoteCore
import SwiftUI
import UIKit
import os

private let coverLog = Logger(subsystem: "pl.dmq.peering", category: "connecting-screen")

extension SessionSurface {
    /// Everything ``SessionCover`` decides from. The name is the one the screen's change handler asks for.
    var connectingTrigger: SessionCover.Facts {
        let session = model.activeSession
        return SessionCover.Facts(
            phase: model.phase,
            isDialling: model.isDialling,
            isBeingPutBack: model.isBeingPutBack,
            isComingBack: session?.isComingBack == true,
            isReturningFromBackground: model.connectingCover.isReturningFromBackground,
            isUnderConnectingScreen: model.connectingCover.isShown && !model.connectingCover.isRelaunchCover,
            isUnderRelaunchCover: model.connectingCover.isRelaunchCover,
            // Read, not observed: it only says where the app was when a reconnect began.
            isInFront: UIApplication.shared.applicationState != .background,
            framesArrived: model.frameArrived,
            drawsNoPicture: session?.mode == .workspace,
            isStalled: model.linkIsStalled,
            canMoveToRelay: session?.connectionPath == .lan && session?.wire?.relayAccess != nil,
            attempt: model.reconnectAttempt,
            overRelay: session?.connectionPath.map { $0 != .lan },
            lastAnswerAt: session?.lastControlAnswerAt,
            // A redial is a new session object, so its identity is the dial's.
            connection: session.map(ObjectIdentifier.init),
            isStreamDescribed: session?.hasHadPicture == true,
            showsPicture: session?.mode.showsPicture ?? true
        )
    }

    /// Up only for a connection being opened that is ready before its first picture; a session coming back has the reconnecting screen. See ``SessionCover``.
    var showsConnectingSequence: Bool { sessionCover.screen == .connecting }

    var connectStage: Int {
        sessionCover.connectingStep(phase: model.phase, framesArrived: model.frameArrived)
    }

    func updateConnectingSequence() {
        updateSessionCover()
    }

    func updateSessionCover() {
        let facts = connectingTrigger
        let screenBefore = sessionCover.screen
        linkRecoveryRecheckAt = sessionCover.update(facts, recovery: &linkRecovery, now: .now)
        if facts.isReturningFromBackground, facts.returnHasEnded { model.connectingCover.isReturningFromBackground = false }
        noteSequenceForKeyboard()
        guard sessionCover.screen != screenBefore else { return }
        coverLog.notice("""
            session cover \(String(describing: screenBefore), privacy: .public) to \(String(describing: sessionCover.screen), privacy: .public), \
            phase \(facts.phase.logName, privacy: .public), frames \(facts.framesArrived)
            """)
        if sessionCover.screen != nil { loadCoverWallpaper() }
    }

    /// Called when the sequence has played its finish over this connection's first picture.
    func endSequence() {
        withAnimation(Motion.settle) { sessionCover.connectingFinished() }
        noteSequenceForKeyboard()
    }

    private func noteSequenceForKeyboard() {
        let isUp = sessionCover.screen == .connecting
        if model.connectingCover.showsSessionSequence != isUp { model.connectingCover.showsSessionSequence = isUp }
    }

    /// The Mac's wallpaper for whichever screen is up. The store's copy first: it is the one for the Mac on screen.
    var coverWallpaper: WallpaperStore.Prepared? {
        model.currentHostID.flatMap(WallpaperStore.cached(hostID:)) ?? restoreWallpaper
    }

    private func loadCoverWallpaper() {
        guard let hostID = model.currentHostID else { return }
        if let cached = WallpaperStore.cached(hostID: hostID) { restoreWallpaper = cached; return }
        Task {
            let prepared = await WallpaperStore.loadPrepared(hostID: hostID)
            withAnimation(.easeOut(duration: 0.25)) { restoreWallpaper = prepared }
        }
    }
}
