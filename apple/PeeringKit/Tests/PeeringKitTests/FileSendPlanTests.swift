import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("What becomes of each item sent from the Mac")
struct FileSendPlanTests {
    private static let id = UUID(uuidString: "00000000-0000-4000-8000-000000000001")!

    private func plan(_ items: [FileSendPlan.Item]) -> FileSendPlan {
        FileSendPlan(items: items, makeID: { Self.id })
    }

    private func file(_ path: String, bytes: Int64?, readable: Bool = true) -> FileSendPlan.Item {
        FileSendPlan.Item(path: path, isFolder: false, byteCount: bytes, isReadable: readable)
    }

    @Test("a readable file becomes an offer named after its last component")
    func fileBecomesOffer() {
        let result = plan([file("/Users/me/Desktop/report.pdf", bytes: 2_100_000)])
        #expect(result.offers == [FileOffer(id: Self.id, name: "report.pdf", path: "/Users/me/Desktop/report.pdf", byteCount: 2_100_000, isFolder: false)])
        #expect(result.refusals.isEmpty)
    }

    @Test("a file at the download limit goes, one byte more does not")
    func limitIsInclusive() {
        let limit = FileDownloadLimits.maximumBytes
        #expect(plan([file("/a/at-limit", bytes: limit)]).offers.count == 1)
        #expect(plan([file("/a/over", bytes: limit + 1)]).refusals == [.tooLarge(name: "over")])
    }

    @Test("a folder is offered with no size, whatever the disk said: its zip is measured later")
    func folderHasNoSize() {
        let folder = FileSendPlan.Item(path: "/Users/me/Photos", isFolder: true, byteCount: FileDownloadLimits.maximumBytes * 4, isReadable: true)
        let result = plan([folder])
        #expect(result.offers.first?.isFolder == true)
        #expect(result.offers.first?.byteCount == nil)
    }

    @Test("an unreadable item is refused, even a small one")
    func unreadableRefused() {
        #expect(plan([file("/private/secret", bytes: 10, readable: false)]).refusals == [.unreadable(name: "secret")])
    }

    @Test("a file whose size could not be read is still offered: the Mac refuses it at read time if it must")
    func unknownSizeOffered() {
        #expect(plan([file("/a/b", bytes: nil)]).offers.count == 1)
    }

    @Test("a mixed drop keeps the good items in order and lists every refusal")
    func mixedDrop() {
        let result = plan([
            file("/a/one.txt", bytes: 1),
            file("/a/huge.mov", bytes: FileDownloadLimits.maximumBytes + 1),
            file("/a/two.txt", bytes: 2),
            file("/a/locked", bytes: 3, readable: false),
        ])
        #expect(result.offers.map(\.name) == ["one.txt", "two.txt"])
        #expect(result.refusals == [.tooLarge(name: "huge.mov"), .unreadable(name: "locked")])
    }

    @Test("nothing dropped is nothing to send")
    func emptyDrop() {
        let result = plan([])
        #expect(result.offers.isEmpty && result.refusals.isEmpty)
    }
}
