import Testing
@testable import PeeringKit

struct SpotlightRankingTests {
    private func item(_ id: String, _ title: String, _ kind: SpotlightItem.Kind = .apps) -> SpotlightItem {
        SpotlightItem(id: id, kind: kind, title: title)
    }

    private func ids(_ sections: [SpotlightSection]) -> [String] {
        sections.flatMap(\.items).map(\.id)
    }

    @Test func aTitleThatStartsWithTheQueryOutranksAWordInsideAndALooseMatch() {
        let items = [item("loose", "Script Editor"), item("word", "Google Chrome"), item("start", "Chess")]
        #expect(ids(SpotlightRanking.sections(items, query: "ch", recents: [])) == ["start", "word"])
        #expect(ids(SpotlightRanking.sections(items, query: "ri", recents: [])) == ["loose"])
    }

    @Test func initialsAndAccentsStillFindTheirTarget() {
        let items = [item("vsc", "Visual Studio Code"), item("zdj", "Zdjęcia")]
        #expect(ids(SpotlightRanking.sections(items, query: "vsc", recents: [])) == ["vsc"])
        #expect(ids(SpotlightRanking.sections(items, query: "zdjecia", recents: [])) == ["zdj"])
    }

    @Test func resultsAreGroupedInAFixedOrderAndEachGroupIsCapped() {
        let items = [item("f", "Notes.txt", .files), item("a", "Notes")] + (0..<9).map { item("w\($0)", "Notes \($0)", .windows) }
        let sections = SpotlightRanking.sections(items, query: "notes", recents: [], limitPerKind: 3)
        #expect(sections.map(\.kind) == [.apps, .windows, .files])
        #expect(sections[1].items.count == 3)
    }

    @Test func aFileTheMacFoundIsKeptEvenWhenItsNameDoesNotMatchTheWayTheRankingDoes() {
        let found = item("f", "report-final.pdf", .files)
        #expect(ids(SpotlightRanking.sections([found], query: "final report", recents: [])) == ["f"])
    }

    @Test func anEmptyQueryShowsRecentPicksNewestFirstAndSkipsOnesThatAreGone() {
        let items = [item("a", "Safari"), item("b", "Xcode")]
        let sections = SpotlightRanking.sections(items, query: " ", recents: ["b", "gone", "a"])
        #expect(sections.map(\.kind) == [nil])
        #expect(ids(sections) == ["b", "a"])
    }

    @Test func pickingAgainMovesAnEntryToTheFrontAndTheListStaysShort() {
        var recents = (0..<8).map(String.init)
        recents = SpotlightRanking.recording("5", in: recents)
        #expect(recents.first == "5")
        #expect(recents.count == 8)
        #expect(SpotlightRanking.recording("new", in: recents).count == 8)
    }
}
