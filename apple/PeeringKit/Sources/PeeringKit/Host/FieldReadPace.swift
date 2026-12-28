import RemoteCore

/// When the text field a phone types into is read: on what its app announces where that has proved enough, and ten times a second everywhere else.
///
/// An app that takes an observer does not have to tell it anything, so the observer is not relied on until the field's own changes have come with an announcement, and never again in an app caught changing without one.
/// Pure. The caller touches it on one queue.
public struct FieldReadPace: Sendable {
    public typealias Instant = ContinuousClock.Instant

    public enum Announcement: Sendable {
        /// The keyboard went to another element.
        case focus
        /// The text or the selection changed.
        case contents
        /// The window moved or changed size, and the caret with it.
        case layout
    }

    public enum Change: Sendable, Equatable {
        case none
        /// Only where the caret is drawn, as scrolling does.
        case caret
        case contents
    }

    /// How often the caller comes by. The phone's picture glides after the caret, and at three reads a second it trailed the typing in visible steps.
    public static let beat: Duration = .milliseconds(100)
    static let quietBeat: Duration = .milliseconds(500)
    /// How long a field is read on every beat after something happened to it.
    static let settling: Duration = .seconds(2)
    /// A read can see a change a moment before its announcement arrives.
    static let latestAnnouncement: Duration = .milliseconds(250)
    /// Apps announce a new text and its new selection one after the other: one read takes both.
    static let pairing: Duration = .milliseconds(20)
    static let proofsNeeded = 3

    private var process: Int32?
    private var isObserved = false
    private var proofs = 0
    private var silentProcesses: Set<Int32> = []
    private var readAt: Instant?
    private var contentsAnnouncedAt: Instant?
    private var layoutAnnouncedAt: Instant?
    private var stirredAt: Instant?
    private var changedAt: Instant?
    /// A change read with nothing yet to explain it.
    private var unexplained: (change: Change, at: Instant)?

    public init() {}

    /// Another field is watched from here on.
    public mutating func watch(process: Int32, isObserved: Bool, at now: Instant) {
        judgeUnexplained(at: now)
        self.process = process
        self.isObserved = isObserved
        proofs = 0
        readAt = nil
        contentsAnnouncedAt = nil
        layoutAnnouncedAt = nil
        unexplained = nil
        changedAt = now
    }

    /// - Parameter time: when the app said so, which can be before a read already reported.
    public mutating func announced(_ announcement: Announcement, at time: Instant) {
        judgeUnexplained(at: time)
        switch announcement {
        case .focus: return
        case .contents: contentsAnnouncedAt = time
        case .layout: layoutAnnouncedAt = time
        }
        guard let unexplained, announcement == .contents || unexplained.change == .caret else { return }
        if unexplained.change == .contents { proofs += 1 }
        self.unexplained = nil
    }

    /// Something the app has no part in may have moved the field or its caret: input on the Mac, or another picture on the phone.
    public mutating func stirred(at time: Instant) {
        stirredAt = max(stirredAt ?? time, time)
    }

    public func shouldRead(at now: Instant) -> Bool {
        guard let readAt, isTrusted, !isCaughtSilent(at: now) else { return true }
        let happenings = [contentsAnnouncedAt, layoutAnnouncedAt, stirredAt, changedAt].compactMap(\.self)
        if happenings.contains(where: { now - $0 < Self.settling }) { return true }
        return now - readAt >= Self.quietBeat
    }

    /// - Parameter time: when the read began: what is announced after that may not be in it.
    public mutating func didRead(startedAt time: Instant, found change: Change) {
        judgeUnexplained(at: time)
        let previous = readAt
        readAt = time
        guard change != .none else { return }
        changedAt = time
        if let contentsAnnouncedAt, previous.map({ contentsAnnouncedAt > $0 }) ?? true {
            if change == .contents { proofs += 1 }
        } else if change == .contents || !isCaretExplained(at: time) {
            unexplained = (change, time)
        }
    }

    /// How long to wait with the read an announcement asks for. An app that announces without end is still read no more than once a beat.
    public func delay(afterAnnouncementAt now: Instant) -> Duration {
        guard let readAt else { return Self.pairing }
        return max(Self.pairing, Self.beat - (now - readAt))
    }

    /// The first state of a field is no change of it.
    public static func change(from last: FieldState?, to state: FieldState) -> Change {
        guard let last, last != state else { return .none }
        let sameContents = last.text == state.text
            && last.selectionLocation == state.selectionLocation
            && last.selectionLength == state.selectionLength
        return sameContents ? .caret : .contents
    }

    private var isTrusted: Bool {
        guard let process, isObserved, proofs >= Self.proofsNeeded else { return false }
        return !silentProcesses.contains(process)
    }

    private func isCaretExplained(at time: Instant) -> Bool {
        [layoutAnnouncedAt, stirredAt].compactMap(\.self).contains { time - $0 < Self.settling }
    }

    private func isCaughtSilent(at now: Instant) -> Bool {
        unexplained.map { now - $0.at > Self.latestAnnouncement } ?? false
    }

    private mutating func judgeUnexplained(at now: Instant) {
        guard isCaughtSilent(at: now) else { return }
        unexplained = nil
        if let process { silentProcesses.insert(process) }
    }
}
