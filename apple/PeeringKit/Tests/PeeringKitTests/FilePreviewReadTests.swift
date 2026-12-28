import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("A file preview reads the head, then as much as its kind is worth, and sends text only as whole characters")
struct FilePreviewReadTests {
    private let caps = FilePreviewRead.Caps(text: 100, drawn: 1_000)

    // MARK: - How far to read

    @Test func theHeadIsReadUpToTheProbeAndNoFurtherThanTheFile() {
        #expect(FilePreviewRead.probeLength(totalBytes: 10) == 10)
        #expect(FilePreviewRead.probeLength(totalBytes: RemoteFileKind.probeBytes * 3) == RemoteFileKind.probeBytes)
        #expect(FilePreviewRead.probeLength(totalBytes: 0) == 0)
    }

    @Test func textIsCarriedUpToTheTextCap() {
        #expect(FilePreviewRead.byteLimit(kind: .text, probedBytes: 50, totalBytes: 5_000, caps: caps) == 100)
        #expect(FilePreviewRead.byteLimit(kind: .text, probedBytes: 50, totalBytes: 60, caps: caps) == 60)
    }

    @Test func whatIsDrawnIsCarriedUpToTheLargerCap() {
        for kind in [RemoteFileKind.image, .svg, .pdf] {
            #expect(FilePreviewRead.byteLimit(kind: kind, probedBytes: 50, totalBytes: 5_000, caps: caps) == 1_000)
            #expect(FilePreviewRead.byteLimit(kind: kind, probedBytes: 50, totalBytes: 700, caps: caps) == 700)
        }
    }

    /// The phone fetches the rest by range, to disk.
    @Test func aVideoCarriesOnlyTheHeadAlreadyRead() {
        #expect(FilePreviewRead.byteLimit(kind: .video, probedBytes: 50, totalBytes: 5_000_000, caps: caps) == 50)
    }

    // MARK: - What is sent

    @Test func aPictureAPDFAndAVideoAreSentAsRead() {
        let bytes = Data([0xFF, 0xD8, 0xFF, 0x00, 0xC3])
        for kind in [RemoteFileKind.image, .pdf, .video] {
            #expect(FilePreviewRead.shown(bytes, as: kind) == bytes)
        }
    }

    @Test func textThatIsWholeIsSentAsRead() {
        let text = Data("zażółć gęślą jaźń".utf8)
        #expect(FilePreviewRead.shown(text, as: .text) == text)
        #expect(FilePreviewRead.shown(Data(), as: .text) == Data())
    }

    /// The cap can cut through a character of up to four bytes, leaving one to three of them behind.
    @Test func textCutThroughACharacterLosesOnlyThatCharacter() {
        let whole = Data("ab".utf8)
        let emoji = Data("😀".utf8)
        for kept in 1...3 {
            #expect(FilePreviewRead.shown(whole + emoji.prefix(kept), as: .text) == whole)
        }
        #expect(FilePreviewRead.shown(Data("<svg>é".utf8).dropLast(), as: .svg) == Data("<svg>".utf8))
    }

    @Test func bytesThatAreNotTextEvenWithTheirEndTrimmedAreRefused() {
        let broken = Data([0x61, 0xFF, 0xFE, 0x62, 0x63, 0x64, 0x65])
        #expect(FilePreviewRead.shown(broken, as: .text) == nil)
        #expect(FilePreviewRead.shown(broken, as: .svg) == nil)
    }
}
