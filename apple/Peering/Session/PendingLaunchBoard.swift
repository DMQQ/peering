import Observation
import PeeringKit

/// The apps asked for and not yet seen arrive, observable so a spinner follows it. Its own object because the session model is already past the size a file should be.
@Observable
@MainActor
final class PendingLaunchBoard {
    static let shared = PendingLaunchBoard()

    var launches = PendingLaunches()

    private init() {}
}
