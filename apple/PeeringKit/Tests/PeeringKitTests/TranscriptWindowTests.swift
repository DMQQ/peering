import Testing

@testable import PeeringKit

@Suite("A long conversation builds only its newest rows first")
struct TranscriptWindowTests {
    private func fitted(total: Int, height: Double = 852) -> TranscriptWindow {
        var window = TranscriptWindow()
        window.fit(screenHeight: height, total: total)
        return window
    }

    @Test func aShortConversationHidesNothing() {
        #expect(TranscriptWindow().hidden(of: 12) == 0)
    }

    @Test func aPageIsAboutAScreenAndAHalfOfRows() {
        #expect(TranscriptWindow.pageRows(forScreenHeight: 852) == 23)
        #expect(TranscriptWindow.pageRows(forScreenHeight: 100) == 12)
    }

    @Test func aLongOneHidesAllButTheNewestPage() {
        let window = fitted(total: 1000)
        #expect(window.hidden(of: 1000) == 1000 - window.pageRows)
    }

    @Test func rowsThatArriveLaterDoNotMoveTheStartOfTheWindow() {
        let window = fitted(total: 1000)
        #expect(window.hidden(of: 1005) == 1000 - window.pageRows)
    }

    @Test func revealingBringsInAPageAndStopsAtTheStart() {
        var window = fitted(total: 60)
        let page = window.pageRows
        #expect(window.hidden(of: 60) == 60 - page)
        window.revealOlder(total: 60)
        #expect(window.hidden(of: 60) == max(0, 60 - 2 * page))
        window.revealOlder(total: 60)
        window.revealOlder(total: 60)
        #expect(window.hidden(of: 60) == 0)
    }

    @Test func aTranscriptThatShrinksNeverHidesMoreThanItHas() {
        let window = fitted(total: 1000)
        #expect(window.hidden(of: 30) == 30)
        #expect(window.hidden(of: 0) == 0)
    }
}
