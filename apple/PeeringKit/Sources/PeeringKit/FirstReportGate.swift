/// Holds what needs to know the network until iOS has said what it is: a route chosen before that read the phone as off Wi-Fi.
@MainActor
public final class FirstReportGate {
    private var isReported = false
    private var waiting: [() -> Void] = []

    public init() {}

    public func whenReported(_ action: @escaping () -> Void) {
        guard isReported else { return waiting.append(action) }
        action()
    }

    public func reported() {
        isReported = true
        let actions = waiting
        waiting = []
        for action in actions { action() }
    }
}
