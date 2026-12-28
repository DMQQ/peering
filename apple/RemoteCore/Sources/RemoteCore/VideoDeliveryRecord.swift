import Foundation

/// What a session's picture went through, for the one analytics event that says whether a network let video through.
public struct VideoDeliveryRecord: Sendable, Equatable {
    /// How often the session asked the Mac to describe the stream again, see ``VideoConfigWatch``.
    public private(set) var descriptionAsks = 0
    private var readyAt: TimeInterval?
    private var firstPictureAt: TimeInterval?

    public init(readyAt: TimeInterval? = nil) {
        self.readyAt = readyAt
    }

    public mutating func notePicture(at now: TimeInterval) {
        if firstPictureAt == nil { firstPictureAt = now }
    }

    public mutating func noteDescriptionAsked() {
        descriptionAsks += 1
    }

    /// `nil` when no picture ever arrived.
    public var firstPictureMilliseconds: Int? {
        guard let readyAt, let firstPictureAt, firstPictureAt >= readyAt else { return nil }
        return Int(((firstPictureAt - readyAt) * 1000).rounded())
    }
}
