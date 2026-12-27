/// Whether a capture stream that started with the picture alone still owes its sound.
public struct DeferredSound: Sendable, Equatable {
    private var pictureStartedAt: ContinuousClock.Instant?

    /// - Parameter wanted: whether the stream is to carry the Mac's sound at all.
    public init(wanted: Bool, pictureStartedAt: ContinuousClock.Instant) {
        self.pictureStartedAt = wanted ? pictureStartedAt : nil
    }

    public var isOwed: Bool { pictureStartedAt != nil }

    /// The update that carries the sound went through. How long after the picture, once; nil when nothing was owed.
    public mutating func joined(at now: ContinuousClock.Instant) -> Duration? {
        guard let started = pictureStartedAt else { return nil }
        pictureStartedAt = nil
        return now - started
    }
}
