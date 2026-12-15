import Foundation
import PeeringKit
import RemoteCore
import Testing

private let locked = NoticePayload(message: "This Mac is locked.", symbol: "lock.fill", lockedDisplayID: 1, code: NoticeCode.screenLocked.rawValue)
private let asleep = NoticePayload(message: "This Mac's screen is asleep.", code: NoticeCode.screenAsleep.rawValue)

private func observing(_ notices: [NoticePayload?]) -> [Bool] {
    var gate = MacUnlockGate()
    return notices.map { gate.observe($0) }
}

@Test func gateShowsOncePerLock() {
    #expect(observing([locked, locked, nil, locked]) == [true, false, false, true])
}

@Test func gateIgnoresOtherNotices() {
    #expect(observing([asleep, nil]) == [false, false])
}

@Test func gateTreatsALockedDisplayFromAnOlderMacAsLocked() {
    #expect(observing([NoticePayload(message: nil, lockedDisplayID: 3)]) == [true])
}

@Test func requestReopensOnlyWhileLocked() {
    var gate = MacUnlockGate()
    let shown = gate.observe(locked)
    let answers = [gate.request(locked), gate.request(nil), gate.request(asleep)]
    #expect(shown)
    #expect(answers == [true, false, false])
}

@Test func primaryAsksForThePasswordUntilOneIsSaved() {
    #expect(MacUnlockCopy.primary(hasSavedPassword: false, biometry: .faceID) == .enterPassword)
    #expect(MacUnlockCopy.primary(hasSavedPassword: true, biometry: .touchID) == .continueWith(.touchID))
    #expect(MacUnlockCopy.primary(hasSavedPassword: true, biometry: .none) == .enterPassword)
}

@Test func routeIsRelayOnlyForARelayedSession() {
    #expect(MacUnlockCopy.route(for: .relay) == .relay)
    #expect(MacUnlockCopy.route(for: .lan) == .sameNetwork)
    #expect(MacUnlockCopy.route(for: .direct) == .sameNetwork)
}

@Test func typingUsesKeysWhereMappedAndEndsWithReturn() {
    let commands = MacUnlockKeystrokes.typing("aB€") { character in
        switch character {
        case "a": return (0, false)
        case "B": return (11, true)
        default: return nil
        }
    }
    #expect(commands == [
        .keyDown(keyCode: 0, modifiers: []), .keyUp(keyCode: 0, modifiers: []),
        .keyDown(keyCode: 11, modifiers: .shift), .keyUp(keyCode: 11, modifiers: .shift),
        .textInput("€"),
        .keyDown(keyCode: 36, modifiers: []), .keyUp(keyCode: 36, modifiers: []),
    ])
}

private final class MemoryBacking: MacPasswordBacking, @unchecked Sendable {
    // Guarded by `lock`.
    private let lock = NSLock()
    private var items: [String: Data] = [:]

    func save(_ secret: Data, account: String) throws { lock.withLock { items[account] = secret } }
    func read(account: String, reason: String) throws -> Data? { lock.withLock { items[account] } }
    func contains(account: String) -> Bool { lock.withLock { items[account] != nil } }
    func delete(account: String) throws { lock.withLock { items[account] = nil } }
}

@Test func storeKeepsOnePasswordPerMac() throws {
    let store = MacPasswordStore(backing: MemoryBacking())
    try store.save("one", hostID: "A")
    try store.save("two", hostID: "B")
    #expect(try store.password(hostID: "A", reason: "") == "one")
    #expect(store.hasPassword(hostID: "B"))
    try store.forget(hostID: "A")
    #expect(!store.hasPassword(hostID: "A"))
    #expect(try store.password(hostID: "A", reason: "") == nil)
    #expect(try store.password(hostID: "B", reason: "") == "two")
}

@Test func aPromptOutsideThePictureIsAskingForAPasswordButIsNotALock() {
    let prompt = ScreenNotice.promptOutsidePicture.payload(lockedDisplayID: nil, promptDisplayID: 1)
    #expect(MacUnlockGate.isAskingForPassword(prompt))
    #expect(!MacUnlockGate.isLocked(prompt))
    #expect(!MacUnlockGate.isAskingForPassword(nil))
}

@Test func aPasswordWindowOpensTheSheetOncePerPrompt() {
    var gate = MacUnlockGate()
    let prompt = ScreenNotice.promptOutsidePicture.payload(lockedDisplayID: nil, promptDisplayID: 1)
    let first = gate.observePrompt(prompt)
    let repeated = gate.observePrompt(prompt)
    let cleared = gate.observePrompt(nil)
    let next = gate.observePrompt(prompt)
    #expect(first)
    #expect(!repeated)
    #expect(!cleared)
    #expect(next)
}

