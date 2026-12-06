import PeeringKit
import RemoteCore
import SwiftUI

extension SessionSurface {
    var showsTerminals: Bool {
        get { route.hubIsOpen }
        nonmutating set { route = newValue ? route.withHub(steps: route.steps) : route.base }
    }

    var dueScreenTours: [Tour] {
        guard model.phase == .ready, !showsLandscapeHint, !hasSeenTourScreen else { return [] }
        return [.screen]
    }
}
