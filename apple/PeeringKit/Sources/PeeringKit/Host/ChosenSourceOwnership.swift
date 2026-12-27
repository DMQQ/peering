import Foundation

/// Whether the source a client chose stays chosen once a connection of its that had paused the picture has closed.
public enum ChosenSourceOwnership {
    /// - Parameters:
    ///   - departing: the key of the client whose paused connection closed.
    ///   - someoneIsServed: whether any connection is owed the picture now.
    ///   - stillConnected: the keys of the connections left here that are not being served, paused or on standby.
    public static func survivesPausedDeparture(of departing: Data?, someoneIsServed: Bool, stillConnected: [Data?]) -> Bool {
        if someoneIsServed { return true }
        guard let departing else { return false }
        return stillConnected.contains(departing)
    }
}
