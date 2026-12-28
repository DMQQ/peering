extension SessionEffects.EndReason {
    /// Whether the server's input ends with this: shut for good, then everything down let go, before anything else is undone and whether or not held input is listed.
    ///
    /// A phone's key goes down from the network queue as soon as its session is admitted, before the main actor has heard of the connect that lists it. And the sessions of a server that stops go on sending for a moment, to the end of the process at a quit, so a key pressed after the release stayed down with nothing left to let it go.
    /// Not when the last client leaves: the server stays up, and the next phone's input has to get through.
    public var endsInput: Bool {
        switch self {
        case .lastClientLeft: false
        case .hostStopped, .quit: true
        }
    }
}
