package pl.dmq.peering.session.screen.search

import org.junit.Test
import org.junit.Assert.assertEquals

class SearchRankingTest {
    private fun item(id: String, title: String, kind: SearchKind = SearchKind.APPS) = SearchItem(id, kind, title)

    private fun ids(items: List<SearchItem>, query: String, recents: List<String> = emptyList()) =
        SearchRanking.sections(items, query, recents).flatMap { it.items }.map { it.id }

    @Test
    fun aStartOutranksAWordInsideAndALooseMatch() {
        val items = listOf(item("loose", "Script Editor"), item("word", "Google Chrome"), item("start", "Chess"))
        assertEquals(listOf("start", "word"), ids(items, "ch"))
        assertEquals(listOf("loose"), ids(items, "ri"))
    }

    @Test
    fun initialsAccentsAndFullWidthStillFindTheirTarget() {
        val items = listOf(item("vsc", "Visual Studio Code"), item("zdj", "Zdj\u0119cia"), item("wide", "\uff30\uff41\uff47\uff45\uff53"))
        assertEquals(listOf("vsc"), ids(items, "vsc"))
        assertEquals(listOf("zdj"), ids(items, "zdjecia"))
        assertEquals(listOf("wide"), ids(items, "pages"))
    }

    @Test
    fun groupsAreInAFixedOrderAndEachIsCapped() {
        val items = listOf(item("f", "Notes.txt", SearchKind.FILES), item("a", "Notes")) +
            (0 until 9).map { item("w$it", "Notes $it", SearchKind.WINDOWS) }
        val sections = SearchRanking.sections(items, "notes", emptyList(), limitPerKind = 3)
        assertEquals(listOf(SearchKind.APPS, SearchKind.WINDOWS, SearchKind.FILES), sections.map { it.kind })
        assertEquals(listOf("w0", "w1", "w2"), sections[1].items.map { it.id })
    }

    @Test
    fun aFileTheComputerFoundIsKeptWhenItsNameDoesNotMatch() {
        assertEquals(listOf("f"), ids(listOf(item("f", "report-final.pdf", SearchKind.FILES)), "final report"))
    }

    @Test
    fun anEmptyQueryShowsRecentPicksNewestFirstAndSkipsGoneOnes() {
        val items = listOf(item("a", "Safari"), item("b", "Xcode"))
        val sections = SearchRanking.sections(items, " ", listOf("b", "gone", "a"))
        assertEquals(listOf<SearchKind?>(null), sections.map { it.kind })
        assertEquals(listOf("b", "a"), sections.single().items.map { it.id })
        assertEquals(emptyList<SearchSection>(), SearchRanking.sections(items, "", emptyList()))
    }

    @Test
    fun pickingAgainMovesAnEntryToTheFrontAndTheListStaysShort() {
        val eight = (0 until 8).map(Int::toString)
        val again = SearchRanking.recording("5", eight)
        assertEquals(listOf("5", "0", "1", "2", "3", "4", "6", "7"), again)
        assertEquals(listOf("new", "0", "1", "2", "3", "4", "5", "6"), SearchRanking.recording("new", eight))
    }
}
