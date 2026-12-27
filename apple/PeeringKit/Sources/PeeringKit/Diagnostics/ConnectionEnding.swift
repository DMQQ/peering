/// Why the Mac's end of a connection is gone, in the order the causes outrank each other, for the one line that says it.
public struct ConnectionEnding: Equatable, Sendable {
    public var saidGoodbye: Bool
    public var closedByHost: Bool
    public var endedForSilence: Bool
    public var failedHere: Bool
    public var transportError: String?

    public init(saidGoodbye: Bool, closedByHost: Bool, endedForSilence: Bool, failedHere: Bool, transportError: String?) {
        self.saidGoodbye = saidGoodbye
        self.closedByHost = closedByHost
        self.endedForSilence = endedForSilence
        self.failedHere = failedHere
        self.transportError = transportError
    }

    /// Silence and a failure come before the plain close, since both end by the Mac closing; any of them comes before the error, since a connection closed from this end reports its own cancel as one.
    public var cause: String {
        if endedForSilence { return "this Mac ended it, the phone had stopped answering" }
        if failedHere { return "this Mac ended it after the failure logged above" }
        if closedByHost { return "this Mac closed it" }
        if saidGoodbye { return "the phone said goodbye" }
        if let transportError { return "the transport failed: \(transportError)" }
        return "the phone closed it without a goodbye"
    }
}
