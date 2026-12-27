import Foundation

extension ClientSession {
    /// What the owner asks of a session, set before its dial.
    struct Options {
        fileprivate(set) var resumeSource: CaptureSource?
        fileprivate(set) var takesOver = false
        fileprivate(set) var sessionRef: String?
        fileprivate(set) var videoFallbackEnabled = true
        fileprivate(set) var relayAccess: RelayAccess?
        fileprivate(set) var relayRoutes = RelayRoutes.live
        /// Set by ``forgetPushTokenQuietly(on:timeout:)`` before the dial: this connection shows and registers nothing.
        private(set) var isQuiet = false

        mutating func makeQuiet() {
            isQuiet = true
        }

        /// A spent allowance stays spent for the session; asked again it was refused every half second until the session failed.
        mutating func relayAllowanceSpent() {
            relayAccess = nil
        }
    }

    /// Read by nothing: there is no second channel to move the picture onto. Kept because the app still sets it.
    public var videoFallbackEnabled: Bool {
        get { lock.withLock { options.videoFallbackEnabled } }
        set { lock.withLock { options.videoFallbackEnabled = newValue } }
    }

    public var resumeSource: CaptureSource? {
        get { lock.withLock { options.resumeSource } }
        set { lock.withLock { options.resumeSource = newValue } }
    }

    /// Asks the Mac to displace the phone that is using it. Honoured only for a Mac this device has paired with: the person chose it.
    public var takesOver: Bool {
        get { lock.withLock { options.takesOver } }
        set { lock.withLock { options.takesOver = newValue } }
    }

    /// Sent in the hello so the Mac can tag its own events with the phone's. See ``ClientHello/sessionRef``.
    public var sessionRef: String? {
        get { lock.withLock { options.sessionRef } }
        set { lock.withLock { options.sessionRef = newValue } }
    }

    /// How to reach this Mac through the relay, for a session that began on the LAN. Set by the app at dial time; nil when the relay is not allowed.
    public var relayAccess: RelayAccess? {
        get { lock.withLock { options.relayAccess } }
        set { lock.withLock { options.relayAccess = newValue } }
    }

    var relayRoutes: RelayRoutes {
        get { lock.withLock { options.relayRoutes } }
        set { lock.withLock { options.relayRoutes = newValue } }
    }
}
