import Foundation

/// When this app last closed its own chat on each conversation, by CLI session id, for ``ConversationOpenElsewhere``.
/// A time is kept only while it can still change that answer, so the list does not grow with every chat ever closed.
///
/// Pure. The caller holds its own lock around each call.
public struct ReleasedConversations: Sendable, Equatable {
    /// Past this a close changes nothing: the last write it could claim as this app's own is already older than ``ConversationOpenElsewhere/window``.
    public static let horizon = ConversationOpenElsewhere.window + ConversationOpenElsewhere.flushSlack

    public private(set) var times: [String: Date] = [:]

    public init() {}

    public mutating func released(_ id: String, at now: Date) {
        times = times.filter { now.timeIntervalSince($0.value) < Self.horizon }
        times[id] = now
    }
}
