import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

struct ClipboardHistoryTests {
    private let now = Date(timeIntervalSince1970: 1_000)

    private func history(_ texts: String...) -> ClipboardHistory {
        ClipboardHistory(entries: texts.map { ClipboardHistoryEntry(text: $0, at: now) })
    }

    private func texts(_ history: ClipboardHistory) -> [String] { history.entries.map(\.text) }

    @Test func aRepeatedTextMovesToTheTop() {
        var kept = history("a", "b", "c")
        kept.received(.text("c"), at: now)
        #expect(texts(kept) == ["c", "a", "b"])
    }

    @Test func theOldestGoesPastTheLimit() {
        var kept = ClipboardHistory()
        for number in 0...ClipboardHistory.limit { kept.received(.text("\(number)"), at: now) }
        #expect(kept.entries.count == ClipboardHistory.limit)
        #expect(kept.entries.first?.text == "\(ClipboardHistory.limit)")
        #expect(kept.entries.last?.text == "1")
    }

    @Test func aSecretIsNotKept() {
        var kept = history("a")
        kept.received(.text("hunter2").markedConcealed(), at: now)
        #expect(texts(kept) == ["a"])
    }

    @Test func aSecretKeptByAnEarlierBuildIsDroppedOnceItIsKnownToBeOne() {
        var kept = history("a", "hunter2")
        kept.received(.text("hunter2").markedConcealed(), at: now)
        #expect(texts(kept) == ["a"])
    }

    @Test func olderEntriesGoBehindWithoutRepeats() {
        var kept = history("new", "both")
        kept.add(older: history("both", "old").entries)
        #expect(texts(kept) == ["new", "both", "old"])
    }

    @Test func aSecretThatComesBackUnmarkedIsStillSecret() {
        var concealed = ConcealedClipboard()
        _ = concealed.received(.text("hunter2").markedConcealed())
        #expect(concealed.received(.text("hunter2")).isConcealed)
        #expect(!concealed.received(.text("hello")).isConcealed)
    }

    @Test func anEmptyClipboardIsNeverASecret() {
        var concealed = ConcealedClipboard()
        _ = concealed.received(.text("").markedConcealed())
        #expect(!concealed.received(.text("")).isConcealed)
    }
}
