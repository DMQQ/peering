import RemoteCore

/// A chat that heard something new before what it had missed: kept apart until the replay fills the hole, since a transcript takes events only in order.
struct AgentStreamGap: Equatable {
    /// More than this waiting means the replay is not coming.
    static let maximumWaiting = 2000

    /// The conversation up to the hole.
    var before: AgentTranscript
    /// What has been said since, already on screen after ``before``.
    var since: [AgentStreamEvent]
}
