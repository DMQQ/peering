import Foundation
import Testing
@testable import RemoteCore

@Suite struct TerminalScreenCursorTests {
    private func screen(_ output: String) -> TerminalScreen {
        var screen = TerminalScreen(columns: 20, rows: 5)
        screen.feed(Data(output.utf8))
        return screen
    }

    @Test func theCursorSitsAfterThePromptOnTheLastLine() {
        let cursor = screen("one\r\n$ ").cursor
        #expect(cursor?.linesFromEnd == 0)
        #expect(cursor?.column == 2)
    }

    @Test func aCursorMovedUpCountsTheLinesUnderIt() {
        let cursor = screen("one\r\ntwo\r\nthree\u{1B}[1;1H").cursor
        #expect(cursor?.linesFromEnd == 2)
        #expect(cursor?.column == 0)
    }

    @Test func aCursorOnTheEmptyLineBelowIsOneUnder() {
        #expect(screen("done\r\n").cursor?.linesFromEnd == -1)
    }

    @Test func aProgramCanHideAndShowIt() {
        #expect(screen("\u{1B}[?25l").cursor == nil)
        #expect(screen("\u{1B}[?25l\u{1B}[?25h").cursor != nil)
    }

    @Test func clearingTheWholeScreenLeavesTheCursorWhereItWas() {
        let visible = screen("one\r\ntwo\r\nab\u{1B}[2Jc").visible
        #expect(visible == ["", "", "  c"])
    }
}
