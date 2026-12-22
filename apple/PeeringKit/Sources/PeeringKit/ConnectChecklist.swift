/// The steps of a first connection with the one under way marked, in the same states as ``ReconnectChecklist``.
public struct ConnectChecklist: Equatable, Sendable {
    public enum Step: CaseIterable, Sendable {
        case reachMac, secure, picture
    }

    public struct Row: Equatable, Sendable {
        public let step: Step
        public let state: ReconnectChecklist.State
    }

    public let rows: [Row]

    /// `reached` counts finished steps: 0 while still reaching the Mac, 3 once the picture has arrived.
    public init(reached: Int) {
        rows = Step.allCases.enumerated().map { index, step in
            Row(step: step, state: index < reached ? .done : index == reached ? .current : .pending)
        }
    }
}
