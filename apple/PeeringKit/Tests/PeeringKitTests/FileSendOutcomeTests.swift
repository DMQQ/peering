import Foundation
import Testing

@testable import PeeringKit

@Suite("What one send from the Mac comes to")
struct FileSendOutcomeTests {
    private let ready = FileSendAvailability.ready(phoneName: "Ana's iPhone")

    private func plan(_ items: [FileSendPlan.Item]) -> FileSendPlan {
        FileSendPlan(items: items)
    }

    private func file(_ path: String, readable: Bool = true) -> FileSendPlan.Item {
        FileSendPlan.Item(path: path, isFolder: false, byteCount: 10, isReadable: readable)
    }

    @Test("with no phone nothing is sent, however good the files")
    func noPhoneSendsNothing() {
        let outcome = FileSendOutcome(availability: .noPhone, plan: plan([file("/a/b.txt")]))
        #expect(outcome == .noPhone)
        #expect(outcome.sendsOffers == false)
    }

    @Test("a phone that cannot receive is named, and sent nothing")
    func olderPhoneSendsNothing() {
        let outcome = FileSendOutcome(availability: .phoneNeedsUpdate(phoneName: "Old iPhone"), plan: plan([file("/a/b.txt")]))
        #expect(outcome == .phoneNeedsUpdate(phoneName: "Old iPhone"))
        #expect(outcome.sendsOffers == false)
    }

    @Test("a ready phone is sent what was offered, and told of what was not")
    func sentWithRefusals() {
        let outcome = FileSendOutcome(availability: ready, plan: plan([file("/a/b.txt"), file("/a/locked", readable: false)]))
        #expect(outcome == .sent(names: ["b.txt"], phoneName: "Ana's iPhone", refusals: [.unreadable(name: "locked")]))
        #expect(outcome.sendsOffers)
    }

    @Test("when every item is refused nothing is sent")
    func everythingRefused() {
        let outcome = FileSendOutcome(availability: ready, plan: plan([file("/a/locked", readable: false)]))
        #expect(outcome == .refused([.unreadable(name: "locked")]))
        #expect(outcome.sendsOffers == false)
    }
}
