import Foundation
import Testing

@testable import PeeringKit

@Suite("Background notice debounce")
struct BackgroundNoticeDebounceTests {
    private let t0 = ContinuousClock.Instant.now
    private let delay = Duration.seconds(BackgroundNoticeDebounce.inactiveDelay)

    @Test("an inactive that ends within the delay tells the Mac nothing")
    func briefInactiveIsSilent() {
        var debounce = BackgroundNoticeDebounce()
        #expect(debounce.becameInactive(now: t0) == .wait(until: (t0 + delay)))
        #expect(debounce.becameActive() == .tell(background: false))
        #expect(debounce.fire(now: (t0 + delay)) == .none)
    }

    @Test("an inactive that lasts past the delay tells the Mac the app left")
    func longInactiveTells() {
        var debounce = BackgroundNoticeDebounce()
        _ = debounce.becameInactive(now: t0)
        #expect(debounce.fire(now: (t0 + delay / 2)) == .none)
        #expect(debounce.fire(now: (t0 + delay)) == .tell(background: true))
        #expect(debounce.fire(now: (t0 + delay * 2)) == .none)
    }

    @Test("background tells the Mac at once and cancels the wait")
    func backgroundIsImmediate() {
        var debounce = BackgroundNoticeDebounce()
        _ = debounce.becameInactive(now: t0)
        #expect(debounce.becameBackground() == .tell(background: true))
        #expect(debounce.fire(now: (t0 + delay * 5)) == .none)
    }

    @Test("a second inactive does not push the deadline out")
    func deadlineStaysPut() {
        var debounce = BackgroundNoticeDebounce()
        _ = debounce.becameInactive(now: t0)
        #expect(debounce.becameInactive(now: (t0 + delay * 0.8)) == .wait(until: (t0 + delay)))
    }

    @Test("an active after only an inactive is not a return from the background")
    func faceIDPromptIsNotAReturn() {
        var debounce = BackgroundNoticeDebounce()
        let atLaunch = debounce.takesBackgroundReturn()
        _ = debounce.becameInactive(now: t0)
        _ = debounce.becameActive()
        let afterPrompt = debounce.takesBackgroundReturn()
        #expect(atLaunch)
        #expect(!afterPrompt)
    }

    @Test("an active after the background is a return, once")
    func backgroundThenActiveIsAReturn() {
        var debounce = BackgroundNoticeDebounce()
        _ = debounce.takesBackgroundReturn()
        _ = debounce.becameBackground()
        let first = debounce.takesBackgroundReturn()
        let second = debounce.takesBackgroundReturn()
        #expect(first)
        #expect(!second)
    }

    @Test("an inactive during our own prompt never tells the Mac")
    func ownPromptIsSilent() {
        var debounce = BackgroundNoticeDebounce()
        _ = debounce.ownPromptChanged(isUp: true, now: t0)
        let wait = debounce.becameInactive(now: t0)
        let fired = debounce.fire(now: t0 + delay * 10)
        let active = debounce.becameActive()
        #expect(wait == .none)
        #expect(fired == .none)
        #expect(active == .tell(background: false))
    }

    @Test("a prompt that comes up after the inactive began does not pause the Mac")
    func promptAfterInactiveIsSilent() {
        var debounce = BackgroundNoticeDebounce()
        _ = debounce.becameInactive(now: t0)
        _ = debounce.ownPromptChanged(isUp: true, now: t0 + delay / 10)
        let fired = debounce.fire(now: t0 + delay)
        #expect(fired == .none)
    }

    @Test("a prompt ending while still inactive restarts the clock")
    func promptEndRestartsClock() {
        var debounce = BackgroundNoticeDebounce()
        _ = debounce.ownPromptChanged(isUp: true, now: t0)
        _ = debounce.becameInactive(now: t0)
        let end = t0 + delay * 4
        let wait = debounce.ownPromptChanged(isUp: false, now: end)
        let early = debounce.fire(now: end + delay / 2)
        let due = debounce.fire(now: end + delay)
        #expect(wait == .wait(until: end + delay))
        #expect(early == .none)
        #expect(due == .tell(background: true))
    }

    @Test("a prompt that ends with the app active tells nothing")
    func promptEndWhileActiveIsSilent() {
        var debounce = BackgroundNoticeDebounce()
        _ = debounce.ownPromptChanged(isUp: true, now: t0)
        _ = debounce.becameInactive(now: t0)
        _ = debounce.becameActive()
        let end = debounce.ownPromptChanged(isUp: false, now: t0 + delay)
        #expect(end == .none)
    }

    @Test("the background during our prompt still tells at once")
    func backgroundDuringPromptTells() {
        var debounce = BackgroundNoticeDebounce()
        _ = debounce.ownPromptChanged(isUp: true, now: t0)
        _ = debounce.becameInactive(now: t0)
        let action = debounce.becameBackground()
        #expect(action == .tell(background: true))
    }
}
