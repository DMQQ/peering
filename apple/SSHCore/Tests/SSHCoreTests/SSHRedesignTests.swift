import Testing

@testable import SSHCore

@Suite("Connect stage")
struct SSHConnectStageTests {
    @Test("the checklist moves from reaching to signing in once the key is accepted")
    func advancesOnAcceptedKey() {
        #expect(SSHConnectStage.reaching.advanced(by: .hostKeyAccepted) == .signingIn)
    }

    @Test("a sign-in that succeeds moves on to the shell")
    func advancesOnConnect() {
        #expect(SSHConnectStage.signingIn.advanced(by: .connected) == .openingShell)
    }

    @Test("output does not move the stage")
    func ignoresOutput() {
        #expect(SSHConnectStage.signingIn.advanced(by: .outputDropped) == .signingIn)
    }
}

@Suite("Server setup steps")
struct SSHSetupStepTests {
    @Test("an empty draft starts on the first step")
    func emptyDraft() {
        let states = SSHHostDraft.stepStates(hostname: "", username: "", port: "22", hasSignIn: true, hasLock: true)
        #expect(states == [.current, .pending, .pending, .pending])
    }

    @Test("the first unfinished step is current")
    func userMissing() {
        let states = SSHHostDraft.stepStates(hostname: "box", username: " ", port: "22", hasSignIn: true, hasLock: true)
        #expect(states == [.done, .current, .pending, .pending])
    }

    @Test("a bad port keeps the first step open")
    func badPort() {
        let states = SSHHostDraft.stepStates(hostname: "box", username: "root", port: "0", hasSignIn: true, hasLock: true)
        #expect(states.first == .current)
    }

    @Test("a missing key stops at the sign-in step")
    func keyMissing() {
        let states = SSHHostDraft.stepStates(hostname: "box", username: "root", port: "22", hasSignIn: false, hasLock: true)
        #expect(states == [.done, .done, .current, .pending])
    }

    @Test("a complete draft has every step done")
    func complete() {
        let states = SSHHostDraft.stepStates(hostname: "box", username: "root", port: "22", hasSignIn: true, hasLock: true)
        #expect(states == [.done, .done, .done, .done])
    }
}

@Suite("Screen tail")
struct SSHScreenTailTests {
    @Test("keeps the last lines that say something")
    func lastNonBlankLines() {
        #expect(SSHScreenTail.lines(from: ["a", "b", "", "c", "d", "e", "  "]) == ["b", "c", "d", "e"])
    }

    @Test("a long line is cut")
    func longLine() {
        let line = String(repeating: "x", count: 200)
        #expect(SSHScreenTail.lines(from: [line]).first?.count == SSHScreenTail.width)
    }

    @Test("an empty screen has no tail")
    func empty() {
        #expect(SSHScreenTail.lines(from: ["", "   "]) == [])
    }
}
