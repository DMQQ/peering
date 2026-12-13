import RemoteCore
import SwiftUI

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
        case .ready: model.frameArrived == 0 ? 2 : 3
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
            if isRestore, connectStage < 3, !showsConnectingSequence {
                loadRestoreWallpaper()
                showsConnectingSequence = true
            }
        case .failed, .confirming:
            model.connectingCover.isReturningFromBackground = false
            showsConnectingSequence = false
        default:
            let shows = isRestore && (model.isDialling || model.phase == .connecting || model.phase == .handshaking)
            if shows, !showsConnectingSequence { loadRestoreWallpaper() }
            showsConnectingSequence = shows
        }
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
