import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("How much of a previewed file the phone keeps")
struct RemoteFilePreviewLimitTests {
    @Test("text is kept to a megabyte, and what is drawn to the eight the Mac sends at most")
    func theCapDependsOnWhetherTheFileIsDrawn() {
        #expect(RemoteFilePreviewLimit.bytes(for: .text) == 1024 * 1024)
        #expect(RemoteFilePreviewLimit.bytes(for: .image) == 8 * 1024 * 1024)
        #expect(RemoteFilePreviewLimit.bytes(for: .svg) == 8 * 1024 * 1024)
    }

    @Test("a piece that ends at the cap is kept, and one that crosses it is dropped")
    func aPieceIsKeptUpToTheCap() {
        let cap = RemoteFilePreviewLimit.bytes(for: .text)

        #expect(RemoteFilePreviewLimit.keeps(pieceAt: 0, count: 4096, of: .text))
        #expect(RemoteFilePreviewLimit.keeps(pieceAt: cap - 4096, count: 4096, of: .text))
        #expect(!RemoteFilePreviewLimit.keeps(pieceAt: cap - 4095, count: 4096, of: .text))
        #expect(RemoteFilePreviewLimit.keeps(pieceAt: cap - 4095, count: 4096, of: .image))
    }

    @Test("an offset no piece can start at is refused, not added to")
    func anImpossibleOffsetIsRefused() {
        #expect(!RemoteFilePreviewLimit.keeps(pieceAt: .max, count: 1, of: .text))
        #expect(!RemoteFilePreviewLimit.keeps(pieceAt: -1, count: 1, of: .text))
    }
}
