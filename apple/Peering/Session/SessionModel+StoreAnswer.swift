import PeeringKit

extension SessionModel {
    /// How long a dial in the first moment of a launch waits for the App Store. Short: a launch with no store in reach must still resume, and the relay checks the receipt itself.
    static let storeAnswerBound: Duration = .seconds(2)

    /// One for the process, like the answer it waits for: what this Apple Account holds.
    static let storeAnswer = FirstReportGate()

    /// Reads what this person holds and lets go of the dials ``onceReadyToDial(_:)`` held, when the store has answered or the bound has passed, whichever is first.
    func readStoreAtLaunch() async {
        Task {
            try? await Task.sleep(for: Self.storeAnswerBound)
            Self.storeAnswer.reported()
        }
        await storeManager.start()
        Self.storeAnswer.reported()
    }

    /// Runs `action` once the store has answered and the network is known.
    /// The purchase gate in ``connect(to:replacing:timeout:racingRelay:)`` reads "nothing to buy" until the store answers, so a dial in the first moment of a launch passed it unarmed, and nothing ends a session afterwards.
    func onceReadyToDial(_ action: @escaping @MainActor () -> Void) {
        Self.storeAnswer.whenReported { [weak self] in self?.onceNetworkIsKnown(action) }
    }
}
