import Foundation

/// When the Mac may send the attached client its next frame. One item goes out at a time; after the client's decoder restarts nothing goes until its description is written and a keyframe arrives.
///
/// Every restart moves to a new generation, so a send that was in flight before it cannot report back into the new one. A lane move that skipped this let an old lane's completion release the hold early: the held keyframe then reached the new lane ahead of its description, and the phone showed black until the next keyframe.
public struct VideoDeliveryGate: Sendable {
    /// Why the client's decoder starts over.
    public enum Restart: Sendable, CaseIterable {
        /// A client took the picture.
        case attached
        /// The stream's description changed: a new source, size or codec.
        case describedAnew
        /// The picture moved onto the control channel, whose decoder has not seen the description.
        case movedToControl
        /// The picture went back to the lane the client prefers, which already holds the description.
        case returnedToPreferredLane
        /// The client went; nothing is owed to anyone.
        case detached

        /// Whether frames wait for the description to be written first.
        var waitsForDescription: Bool {
            switch self {
            case .attached, .describedAnew, .movedToControl: true
            case .returnedToPreferredLane, .detached: false
            }
        }

        var owesKeyframe: Bool { self != .detached }
    }

    /// What a frame offered while a keyframe is owed may do.
    public enum Admission: Sendable, Equatable {
        case send
        /// A delta the decoder cannot use yet.
        case discard
    }

    public private(set) var generation = 0
    /// One item on the wire, or the description being written ahead of everything.
    public private(set) var isBusy = false
    public private(set) var owesKeyframe = false
    public private(set) var keyframeFlight = KeyframeFlight()

    public init() {}

    public var mayStartSend: Bool { !isBusy }

    public mutating func restart(_ reason: Restart) {
        generation &+= 1
        keyframeFlight.reset()
        isBusy = reason.waitsForDescription
        owesKeyframe = reason.owesKeyframe
    }

    /// The decoder lost a frame it would have needed, so the next one it can use is a keyframe. Nothing in flight is affected.
    public mutating func requireKeyframe() {
        owesKeyframe = true
    }

    public mutating func admit(isKeyframe: Bool) -> Admission {
        guard owesKeyframe else { return .send }
        guard isKeyframe else { return .discard }
        owesKeyframe = false
        return .send
    }

    /// - Returns: the generation the send belongs to, or nil while something is already going out.
    public mutating func beginSend(isKeyframe: Bool?) -> Int? {
        guard !isBusy else { return nil }
        isBusy = true
        if let isKeyframe { keyframeFlight.sendStarted(isKeyframe: isKeyframe) }
        return generation
    }

    /// A send that was begun had nothing to put on the wire.
    public mutating func abandonSend(generation sendGeneration: Int) {
        guard sendGeneration == generation else { return }
        isBusy = false
    }

    /// - Returns: nil when the send belongs to a generation a restart has already replaced; otherwise whether a keyframe ask held back during it is due now.
    public mutating func sendFinished(generation sendGeneration: Int, isKeyframe: Bool?) -> SendCompletion? {
        guard sendGeneration == generation else { return nil }
        isBusy = false
        let askDue = isKeyframe.map { keyframeFlight.sendFinished(isKeyframe: $0) } ?? false
        return SendCompletion(keyframeAskDue: askDue && owesKeyframe)
    }

    /// - Returns: whether the description belongs to the current generation, so the frames held behind it may go.
    public mutating func descriptionWritten(generation descriptionGeneration: Int) -> Bool {
        guard descriptionGeneration == generation else { return false }
        isBusy = false
        return true
    }

    /// Whether to ask the encoder for a keyframe now, or once the one already going out has left.
    public mutating func shouldAskForKeyframe() -> Bool {
        keyframeFlight.shouldAsk()
    }

    public struct SendCompletion: Sendable, Equatable {
        public let keyframeAskDue: Bool
    }
}
