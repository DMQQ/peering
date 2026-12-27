/// Whether the connection a session is on has drawn a picture of its own. The renderer counts first pictures for the app's whole run and a redialled session keeps the last frame of the connection before it on screen, so a count above zero, or above what it was when a reconnect began, says nothing about this dial.
public struct ConnectionPicture: Equatable, Sendable {
    private var connection: ObjectIdentifier?
    /// The picture count when this connection was first seen ready.
    private var framesAtStart = 0
    /// Nil before the first look.
    private var framesAtLastLook: Int?
    public private(set) var hasArrived = false

    public init() {}

    /// - Parameters:
    ///   - connection: what the session is connected through, which every dial replaces.
    ///   - isDescribed: the Mac has described this connection's stream. Read only when a connection is first seen already ready: a screen built over a session under way, or one that missed a whole dial, never saw the picture arrive, and on a still stream the count does not move again.
    public mutating func update(connection: ObjectIdentifier?, isReady: Bool, isDescribed: Bool, framesArrived: Int) {
        defer { framesAtLastLook = framesArrived }
        // A picture can only follow the handshake, so whatever was drawn before this connection was ready is an earlier one's.
        guard isReady, connection == self.connection, framesAtLastLook != nil else {
            hasArrived = isReady && isDescribed && framesArrived > (framesAtLastLook ?? 0)
            self.connection = connection
            framesAtStart = framesArrived
            return
        }
        if framesArrived > framesAtStart { hasArrived = true }
    }
}
