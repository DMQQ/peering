import Testing

@testable import RemoteCore

@Suite("Finding a system prompt among the windows")
struct SystemPromptWindowTests {
    private func window(_ owner: String, _ width: Double, _ height: Double) -> WindowFacts {
        WindowFacts(ownerName: owner, width: width, height: height, centerX: 100, centerY: 100)
    }

    @Test("a password dialog from SecurityAgent is found")
    func findsDialog() {
        let dialog = window("SecurityAgent", 260, 384)
        #expect(SystemPromptWindow.first(in: [window("Safari", 900, 700), dialog]) == dialog)
    }

    @Test("a tiny window from a system process is not a dialog")
    func ignoresTiny() {
        #expect(SystemPromptWindow.first(in: [window("SecurityAgent", 20, 20), window("coreautha", 119, 200)]) == nil)
    }

    @Test("a large window from another app is not a system prompt")
    func ignoresOtherOwners() {
        #expect(SystemPromptWindow.first(in: [window("Safari", 260, 384)]) == nil)
    }

    @Test("no windows, no prompt")
    func empty() {
        #expect(SystemPromptWindow.first(in: []) == nil)
    }
}
