import Testing
@testable import PeeringKit

@Suite struct ScreenTextExtractorTests {
    @Test func findsAVerificationCode() {
        let items = ScreenTextExtractor.items(fromLines: ["Your verification code is 482913"])
        #expect(items.contains(ScreenTextItem(kind: .code, value: "482913")))
    }

    @Test func joinsASplitCode() {
        #expect(ScreenTextExtractor.codes(in: "Code: 123 456").map(\.value) == ["123456"])
    }

    @Test func skipsYearsAndTimes() {
        #expect(ScreenTextExtractor.codes(in: "Copyright 2026, at 12:30").isEmpty)
    }

    @Test func findsLinksAndEmails() {
        let items = ScreenTextExtractor.items(fromLines: ["See https://example.com/docs or write to help@example.com"])
        #expect(items.contains { $0.kind == .link && $0.value == "https://example.com/docs" })
        #expect(items.contains { $0.kind == .email && $0.value == "help@example.com" })
        #expect(!items.contains { $0.kind == .link && $0.value.contains("@") })
    }

    @Test func findsPathsButNotALoneSlash() {
        #expect(ScreenTextExtractor.paths(in: "open ~/Projects/app/Package.swift now").map(\.value) == ["~/Projects/app/Package.swift"])
        #expect(ScreenTextExtractor.paths(in: "either / or").isEmpty)
    }

    @Test func keepsErrorLinesWhole() {
        let line = "error: cannot find 'foo' in scope"
        #expect(ScreenTextExtractor.items(fromLines: [line]).contains(ScreenTextItem(kind: .error, value: line)))
    }

    @Test func listsEachValueOnce() {
        let items = ScreenTextExtractor.items(fromLines: ["code 482913", "again 482913"])
        #expect(items.filter { $0.kind == .code }.count == 1)
    }

    @Test func modelAnswerKeepsOnlyTextOnScreen() {
        let lines = ["Invoice INV-2041", "Total due 129.00 EUR"]
        let answer = "Invoice | INV-2041\nTotal | 129.00 EUR\nMade up | ZZZ-999\nno separator"
        let accepted = ScreenTextModelPrompt.accepted(answer, lines: lines, existing: [])
        #expect(accepted.map(\.value) == ["INV-2041", "129.00 EUR"])
        #expect(accepted.first?.label == "Invoice")
    }

    @Test func modelAnswerSkipsWhatTheRulesFound() {
        let existing = [ScreenTextItem(kind: .code, value: "482913")]
        #expect(ScreenTextModelPrompt.accepted("Code | 482913", lines: ["code 482913"], existing: existing).isEmpty)
    }

    @Test("a busy screen gives the first twelve things found, in reading order", arguments: [1, 20])
    func stopsAtTwelve(codesPerLine: Int) {
        let codes = (0..<20).map { String(40_001 + $0) }
        let lines = stride(from: 0, to: codes.count, by: codesPerLine).map { codes[$0..<min($0 + codesPerLine, codes.count)].joined(separator: ", ") }
        #expect(ScreenTextExtractor.items(fromLines: lines).map(\.value) == Array(codes.prefix(12)))
    }
}
