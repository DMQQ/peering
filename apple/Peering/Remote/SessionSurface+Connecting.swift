import RemoteCore
import SwiftUI

struct ConnectingTrigger: Equatable {
    let phase: ClientSession.Phase
    let isDialling: Bool
}

extension SessionSurface {
    var connectingTrigger: ConnectingTrigger {
        ConnectingTrigger(phase: model.phase, isDialling: model.isDialling)
    }

    var connectStage: Int {
        switch model.phase {
        case .connecting: 0
        case .handshaking: 1
        case .ready: model.frameArrived == 0 ? 2 : 3
        default: 0
        }
    }

    /// Only a cold launch putting the last Mac back: a connect from the list is told by ``ConnectingView``, which covers this screen, and a dropped session has the reconnecting card.
    func updateConnectingSequence() {
        let isColdLaunchRestore = model.activeSession?.isComingBack == true && !model.isResumingAfterDrop
        switch model.phase {
        case .ready:
            break
        case .failed, .confirming:
            showsConnectingSequence = false
        default:
            showsConnectingSequence = isColdLaunchRestore && (model.isDialling || model.phase == .connecting || model.phase == .handshaking)
        }
    }
}
