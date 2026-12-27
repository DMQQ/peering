import CoreGraphics
import Foundation
import RemoteCore

enum AgentPermissionModeWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case manual, acceptEdits, plan, auto
    }

    static let all: [AgentPermissionMode] = [
        .manual,
        .acceptEdits,
        .plan,
        .auto,
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: AgentPermissionMode) -> Name {
        switch value {
        case .manual: .manual
        case .acceptEdits: .acceptEdits
        case .plan: .plan
        case .auto: .auto
        }
    }

    static let golden: [Name: String] = [
        .manual: #""manual""#,
        .acceptEdits: #""acceptEdits""#,
        .plan: #""plan""#,
        .auto: #""auto""#,
    ]
}

enum AgentSessionStateWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case idle, working, awaitingApproval, exited, failed
    }

    static let all: [AgentSessionState] = [
        .idle,
        .working,
        .awaitingApproval,
        .exited,
        .failed,
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: AgentSessionState) -> Name {
        switch value {
        case .idle: .idle
        case .working: .working
        case .awaitingApproval: .awaitingApproval
        case .exited: .exited
        case .failed: .failed
        }
    }

    static let golden: [Name: String] = [
        .idle: #""idle""#,
        .working: #""working""#,
        .awaitingApproval: #""awaitingApproval""#,
        .exited: #""exited""#,
        .failed: #""failed""#,
    ]
}

enum AgentPlanStepStatusWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case pending, inProgress, completed
    }

    static let all: [AgentPlanStep.Status] = [
        .pending,
        .inProgress,
        .completed,
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: AgentPlanStep.Status) -> Name {
        switch value {
        case .pending: .pending
        case .inProgress: .inProgress
        case .completed: .completed
        }
    }

    static let golden: [Name: String] = [
        .pending: #""pending""#,
        .inProgress: #""inProgress""#,
        .completed: #""completed""#,
    ]
}

enum AgentChangeKindWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case modified, added, deleted, untracked
    }

    static let all: [AgentChangeKind] = [
        .modified,
        .added,
        .deleted,
        .untracked,
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: AgentChangeKind) -> Name {
        switch value {
        case .modified: .modified
        case .added: .added
        case .deleted: .deleted
        case .untracked: .untracked
        }
    }

    static let golden: [Name: String] = [
        .modified: #""modified""#,
        .added: #""added""#,
        .deleted: #""deleted""#,
        .untracked: #""untracked""#,
    ]
}

enum AgentGitOperationWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case commit, push
    }

    static let all: [AgentGitOperation] = [
        .commit,
        .push,
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: AgentGitOperation) -> Name {
        switch value {
        case .commit: .commit
        case .push: .push
        }
    }

    static let golden: [Name: String] = [
        .commit: #""commit""#,
        .push: #""push""#,
    ]
}

enum AgentGitHubMergeMethodWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case squash, merge, rebase
    }

    static let all: [AgentGitHubMergeMethod] = [
        .squash,
        .merge,
        .rebase,
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: AgentGitHubMergeMethod) -> Name {
        switch value {
        case .squash: .squash
        case .merge: .merge
        case .rebase: .rebase
        }
    }

    static let golden: [Name: String] = [
        .squash: #""squash""#,
        .merge: #""merge""#,
        .rebase: #""rebase""#,
    ]
}

enum AgentRoutineOutcomeWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case running, succeeded, failed, stopped, skipped
    }

    static let all: [AgentRoutineRun.Outcome] = [
        .running,
        .succeeded,
        .failed,
        .stopped,
        .skipped,
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: AgentRoutineRun.Outcome) -> Name {
        switch value {
        case .running: .running
        case .succeeded: .succeeded
        case .failed: .failed
        case .stopped: .stopped
        case .skipped: .skipped
        }
    }

    static let golden: [Name: String] = [
        .running: #""running""#,
        .succeeded: #""succeeded""#,
        .failed: #""failed""#,
        .stopped: #""stopped""#,
        .skipped: #""skipped""#,
    ]
}
