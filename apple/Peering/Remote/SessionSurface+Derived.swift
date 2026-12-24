import PeeringKit
import RemoteCore
import SwiftUI

extension SessionSurface {
    var showsTerminals: Bool {
        get { route.hubIsOpen }
        nonmutating set { route = newValue ? route.withHub(steps: route.steps) : route.base }
    }

    var dueScreenTours: [Tour] {
        // Ready is the handshake: the walkthrough waits until the connect animation has left and there is a picture under it.
        guard model.phase == .ready, model.frameArrived > 0, !showsConnectingSequence, !model.connectingCover.isShown,
              !showsLandscapeHint, !hasSeenTourScreen
        else { return [] }
        return [.screen]
    }
}
