import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("The files the Mac offered this phone")
struct FileOfferInboxTests {
    private func offer(_ name: String) -> FileOffer {
        FileOffer(name: name, path: "/Users/me/\(name)", byteCount: 10, isFolder: false)
    }

    @Test("offers are shown oldest first")
    func oldestFirst() {
        var inbox = FileOfferInbox()
        let first = offer("a"), second = offer("b")
        inbox.receive(first)
        inbox.receive(second)
        #expect(inbox.current == first)
        inbox.dismiss(first.id)
        #expect(inbox.current == second)
    }

    @Test("an offer received twice is held once")
    func repeatIgnored() {
        var inbox = FileOfferInbox()
        let one = offer("a")
        inbox.receive(one)
        inbox.receive(one)
        #expect(inbox.offers.count == 1)
    }

    @Test("past capacity the newest waiting offer gives way, never the one on screen")
    func capacityKeepsTheShownOne() {
        var inbox = FileOfferInbox()
        let shown = offer("shown")
        inbox.receive(shown)
        for index in 1..<FileOfferInbox.capacity { inbox.receive(offer("\(index)")) }
        let extra = offer("extra")
        inbox.receive(extra)
        #expect(inbox.offers.count == FileOfferInbox.capacity)
        #expect(inbox.current == shown)
        #expect(inbox.offers.contains(extra) == false)
    }

    @Test("only the offer on screen can be accepted")
    func acceptOnlyCurrent() {
        var inbox = FileOfferInbox()
        let shown = offer("a"), waiting = offer("b")
        inbox.receive(shown)
        inbox.receive(waiting)
        let acceptedWaiting = inbox.accept(waiting.id)
        #expect(acceptedWaiting == false)
        #expect(inbox.isCurrentAccepted == false)
        let acceptedShown = inbox.accept(shown.id)
        #expect(acceptedShown)
        #expect(inbox.isCurrentAccepted)
    }

    @Test("dismissing the accepted offer clears the acceptance, so the next one starts unaccepted")
    func dismissClearsAcceptance() {
        var inbox = FileOfferInbox()
        let shown = offer("a"), next = offer("b")
        inbox.receive(shown)
        inbox.receive(next)
        inbox.accept(shown.id)
        inbox.dismiss(shown.id)
        #expect(inbox.current == next)
        #expect(inbox.isCurrentAccepted == false)
        #expect(inbox.acceptedID == nil)
    }

    @Test("dismissing a waiting offer leaves the shown one and its acceptance alone")
    func dismissWaiting() {
        var inbox = FileOfferInbox()
        let shown = offer("a"), waiting = offer("b")
        inbox.receive(shown)
        inbox.receive(waiting)
        inbox.accept(shown.id)
        inbox.dismiss(waiting.id)
        #expect(inbox.current == shown)
        #expect(inbox.isCurrentAccepted)
    }

    @Test("a download through the Files browser's slot is the saved offer's, so its card owns it")
    func savedOfferOwnsTheBrowserDownload() {
        var inbox = FileOfferInbox()
        let shown = offer("a")
        let browser = UUID()
        inbox.receive(shown)
        inbox.accept(shown.id)
        #expect(inbox.offer(fetchedThrough: browser, browser: browser) == shown)
    }

    @Test("before Save the browser's download is the Files screen's own")
    func unsavedOfferOwnsNoDownload() {
        var inbox = FileOfferInbox()
        let browser = UUID()
        inbox.receive(offer("a"))
        #expect(inbox.offer(fetchedThrough: browser, browser: browser) == nil)
    }

    @Test("a download through a terminal's slot is never the offer's")
    func anotherSlotIsNotTheOffers() {
        var inbox = FileOfferInbox()
        let shown = offer("a")
        inbox.receive(shown)
        inbox.accept(shown.id)
        #expect(inbox.offer(fetchedThrough: UUID(), browser: UUID()) == nil)
        #expect(inbox.offer(fetchedThrough: UUID(), browser: nil) == nil)
    }

    @Test("the toast leaves a saved offer's download to the card while the card is on screen")
    func cardOnScreenKeepsTheToastDown() {
        var inbox = FileOfferInbox()
        let shown = offer("a")
        let browser = UUID()
        inbox.receive(shown)
        inbox.accept(shown.id)
        #expect(inbox.toastReports(download: browser, browser: browser, cardIsOnScreen: true) == false)
    }

    @Test("with the card under a sheet the toast reports the saved offer's download, or nothing says to keep the app open")
    func coveredCardHandsTheDownloadToTheToast() {
        var inbox = FileOfferInbox()
        let shown = offer("a")
        let browser = UUID()
        inbox.receive(shown)
        inbox.accept(shown.id)
        #expect(inbox.toastReports(download: browser, browser: browser, cardIsOnScreen: false))
    }

    @Test("a download that is not the offer's is the toast's, wherever the card is")
    func otherDownloadsAreAlwaysTheToasts() {
        var inbox = FileOfferInbox()
        let shown = offer("a")
        let browser = UUID(), terminal = UUID()
        #expect(inbox.toastReports(download: browser, browser: browser, cardIsOnScreen: true))
        inbox.receive(shown)
        #expect(inbox.toastReports(download: browser, browser: browser, cardIsOnScreen: true))
        inbox.accept(shown.id)
        #expect(inbox.toastReports(download: terminal, browser: browser, cardIsOnScreen: true))
        #expect(inbox.toastReports(download: terminal, browser: browser, cardIsOnScreen: false))
    }

    @Test("clearing for an ended session drops everything")
    func clearDropsAll() {
        var inbox = FileOfferInbox()
        let shown = offer("a")
        inbox.receive(shown)
        inbox.accept(shown.id)
        inbox.clear()
        #expect(inbox.current == nil)
        #expect(inbox.acceptedID == nil)
    }
}
