import Testing
@testable import PeeringKit

@Suite struct WindowDescriptionSearchTests {
    private let candidates = [
        WindowDescriptionSearch.Candidate(id: "a", title: "Q3 invoices.pdf", application: "Preview"),
        WindowDescriptionSearch.Candidate(id: "b", title: "Inbox", application: "Mail"),
        WindowDescriptionSearch.Candidate(id: "c", title: "main.swift", application: "Xcode"),
    ]

    @Test func asksOnlyWhenNothingMatchesAndTheQueryIsLongEnough() {
        #expect(WindowDescriptionSearch.shouldAsk(query: "the pdf about money", substringMatches: 0))
        #expect(!WindowDescriptionSearch.shouldAsk(query: "pdf", substringMatches: 2))
        #expect(!WindowDescriptionSearch.shouldAsk(query: "pd", substringMatches: 0))
    }

    @Test func promptNumbersEveryCandidate() {
        let prompt = WindowDescriptionSearch.prompt(query: "money", candidates: candidates)
        #expect(prompt.contains("1. Preview: Q3 invoices.pdf"))
        #expect(prompt.contains("3. Xcode: main.swift"))
    }

    @Test func answerMapsNumbersToIdsInOrder() {
        #expect(WindowDescriptionSearch.ids(fromAnswer: "3, 1", candidates: candidates) == ["c", "a"])
    }

    @Test func answerDropsRepeatsAndNumbersOutsideTheList() {
        #expect(WindowDescriptionSearch.ids(fromAnswer: "1, 1, 9, 0", candidates: candidates) == ["a"])
        #expect(WindowDescriptionSearch.ids(fromAnswer: "none", candidates: candidates).isEmpty)
        #expect(WindowDescriptionSearch.ids(fromAnswer: "1", candidates: []).isEmpty)
    }
}
