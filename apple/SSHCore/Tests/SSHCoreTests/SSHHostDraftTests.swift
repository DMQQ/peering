import Testing

@testable import SSHCore

@Suite("What stops a server being saved")
struct SSHHostDraftTests {
    @Test("a port outside 1 to 65535, or not a number, is no port")
    func ports() {
        #expect(SSHHostDraft.port("22") == 22)
        #expect(SSHHostDraft.port(" 2222 ") == 2222)
        #expect(SSHHostDraft.port("65535") == 65535)
        #expect(SSHHostDraft.port("0") == nil)
        #expect(SSHHostDraft.port("222222") == nil)
        #expect(SSHHostDraft.port("ssh") == nil)
        #expect(SSHHostDraft.port("") == nil)
    }

    @Test("a complete draft has no problem")
    func complete() {
        #expect(SSHHostDraft.problem(hostname: "box", username: "root", port: "22", needsPasscode: false, needsKey: false) == nil)
    }

    @Test("the problem named is the first one down the form")
    func order() {
        #expect(SSHHostDraft.problem(hostname: " ", username: "", port: "x", needsPasscode: true, needsKey: true) == .missingHost)
        #expect(SSHHostDraft.problem(hostname: "box", username: "", port: "99999", needsPasscode: true, needsKey: true) == .badPort)
        #expect(SSHHostDraft.problem(hostname: "box", username: " ", port: "22", needsPasscode: true, needsKey: true) == .missingUser)
        #expect(SSHHostDraft.problem(hostname: "box", username: "root", port: "22", needsPasscode: true, needsKey: true) == .passcodeNotSet)
        #expect(SSHHostDraft.problem(hostname: "box", username: "root", port: "22", needsPasscode: false, needsKey: true) == .keyNotAdded)
    }
}
