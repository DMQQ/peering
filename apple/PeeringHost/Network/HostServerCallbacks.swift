import Foundation
import RemoteCore

/// What the host model hands the server to call back into. Set from the main actor, read from the server's queue, so each is behind one lock.
final class HostServerCallbacks: @unchecked Sendable {
    private let lock = NSLock()
    private var pushNeeded: (@Sendable (String, String, String) -> Void)?
    private var agentPushNeeded: (@Sendable (String, String, String, RelayPushAction?) -> Void)?
    private var activityPush: (@Sendable (RelayActivityPush, @escaping @Sendable () -> Void) -> Void)?
    private var agentActivity: (@Sendable (Bool) -> Void)?
    private var directPathChanged: (@Sendable () -> Void)?
    private var event: (@Sendable (HostEvent) -> Void)?
    private var command: (@Sendable (RemoteCommand) -> Void)?
    private var videoConnection: (@Sendable (PeerConnection) -> Void)?
    private var audioRoute: (@Sendable (PeerConnection, PeerConnection) -> Void)?
    private var videoTransport: (@Sendable (Data?, VideoTransportRequest, PeerConnection) -> Void)?
    private var videoKeyRequest: (@Sendable (Data?, RelaySession, Bool, RelayControlBridge?) -> Data?)?
    private var videoEnabled: (@Sendable (Data?, Bool) -> Void)?
    private var clientVideoCodecs: (@Sendable (Data?, [String]?) -> Void)?
    private var hostSettings: (@Sendable (Data?, HostSettings?, @escaping @Sendable (HostSettings) -> Void) -> Void)?
    private var hostSettingsClientLeft: (@Sendable (Data?) -> Void)?
    private var requestClipboard: (@Sendable (@escaping @Sendable (ClipboardPayload?) -> Void) -> Void)?
    private var receiveClipboard: (@Sendable (ClipboardPayload, @escaping @Sendable () -> Void) -> Void)?

    /// Called when a terminal needs attention, or has finished a command worth mentioning.
    var onPushNeeded: (@Sendable (String, String, String) -> Void)? {
        get { lock.withLock { pushNeeded } }
        set { lock.withLock { pushNeeded = newValue } }
    }

    /// Called when an agent chat needs the person while the phone may be suspended; the action, when present, lets the notification answer.
    var onAgentPushNeeded: (@Sendable (String, String, String, RelayPushAction?) -> Void)? {
        get { lock.withLock { agentPushNeeded } }
        set { lock.withLock { agentPushNeeded = newValue } }
    }

    /// Called with a Live Activity update to hand the relay, and a completion to run once it has been sent.
    var onActivityPush: (@Sendable (RelayActivityPush, @escaping @Sendable () -> Void) -> Void)? {
        get { lock.withLock { activityPush } }
        set { lock.withLock { activityPush = newValue } }
    }

    /// Called when the set of chats that are doing something becomes empty, or stops being empty.
    var onAgentActivity: (@Sendable (Bool) -> Void)? {
        get { lock.withLock { agentActivity } }
        set { lock.withLock { agentActivity = newValue } }
    }

    /// Called when a QUIC session's picture moves between the relay and a direct path.
    var onDirectPathChanged: (@Sendable () -> Void)? {
        get { lock.withLock { directPathChanged } }
        set { lock.withLock { directPathChanged = newValue } }
    }

    var onEvent: (@Sendable (HostEvent) -> Void)? {
        get { lock.withLock { event } }
        set { lock.withLock { event = newValue } }
    }

    var onCommand: (@Sendable (RemoteCommand) -> Void)? {
        get { lock.withLock { command } }
        set { lock.withLock { command = newValue } }
    }

    var onVideoConnection: (@Sendable (PeerConnection) -> Void)? {
        get { lock.withLock { videoConnection } }
        set { lock.withLock { videoConnection = newValue } }
    }

    /// Called with a LAN client's video connection and its control connection, which carries the sound so it never queues behind a picture.
    var onAudioRoute: (@Sendable (PeerConnection, PeerConnection) -> Void)? {
        get { lock.withLock { audioRoute } }
        set { lock.withLock { audioRoute = newValue } }
    }

    /// With the client's key and the control connection the request arrived on.
    var onVideoTransport: (@Sendable (Data?, VideoTransportRequest, PeerConnection) -> Void)? {
        get { lock.withLock { videoTransport } }
        set { lock.withLock { videoTransport = newValue } }
    }

    /// A relayed client asks for the video datagram secret, with its key and allocation.
    var onVideoKeyRequest: (@Sendable (Data?, RelaySession, Bool, RelayControlBridge?) -> Data?)? {
        get { lock.withLock { videoKeyRequest } }
        set { lock.withLock { videoKeyRequest = newValue } }
    }

    var onVideoEnabled: (@Sendable (Data?, Bool) -> Void)? {
        get { lock.withLock { videoEnabled } }
        set { lock.withLock { videoEnabled = newValue } }
    }

    /// Called with the key that identifies a client and the codecs it decodes, and with nil once its last session ends.
    var onClientVideoCodecs: (@Sendable (Data?, [String]?) -> Void)? {
        get { lock.withLock { clientVideoCodecs } }
        set { lock.withLock { clientVideoCodecs = newValue } }
    }

    /// A client's key, what it wants changed (`nil` when it only wants to be told), and where to send the settings as they stand afterwards.
    var onHostSettings: (@Sendable (Data?, HostSettings?, @escaping @Sendable (HostSettings) -> Void) -> Void)? {
        get { lock.withLock { hostSettings } }
        set { lock.withLock { hostSettings = newValue } }
    }

    /// Called with a client's key once its last session has ended.
    var onHostSettingsClientLeft: (@Sendable (Data?) -> Void)? {
        get { lock.withLock { hostSettingsClientLeft } }
        set { lock.withLock { hostSettingsClientLeft = newValue } }
    }

    var onRequestClipboard: (@Sendable (@escaping @Sendable (ClipboardPayload?) -> Void) -> Void)? {
        get { lock.withLock { requestClipboard } }
        set { lock.withLock { requestClipboard = newValue } }
    }

    var onReceiveClipboard: (@Sendable (ClipboardPayload, @escaping @Sendable () -> Void) -> Void)? {
        get { lock.withLock { receiveClipboard } }
        set { lock.withLock { receiveClipboard = newValue } }
    }
}
