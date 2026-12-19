import Testing

@testable import PeeringKit

struct AgentCitationTests {
    @Test func blankLinesInsideStayPartOfTheQuote() {
        #expect(AgentCitation.message(quote: "a\n\nb", reply: "x") == "> a\n>\n> b\n\nx")
    }

    @Test func aLongPassageIsClipped() {
        let clipped = AgentCitation.clipped(String(repeating: "x", count: 5_000))
        #expect(clipped.count < 1_300)
        #expect(clipped.hasSuffix("…"))
    }

    @Test func aMessageCarriesTheQuoteAboveTheReply() {
        #expect(AgentCitation.message(quote: "one\ntwo", reply: "why?") == "> one\n> two\n\nwhy?")
    }

    @Test func aMessageWithoutAPassageIsJustTheReply() {
        #expect(AgentCitation.message(quote: "  ", reply: "why?") == "why?")
    }

    @Test func aMessageSplitsBackIntoQuoteAndReply() {
        let split = AgentCitation.split(AgentCitation.message(quote: "a\n\nb", reply: "why?"))
        #expect(split.quote == "a\n\nb")
        #expect(split.body == "why?")
    }

    @Test func aQuoteAtTheFootFromAnEarlierVersionIsFoundToo() {
        let split = AgentCitation.split("why?\n\n> one\n> two\n\n")
        #expect(split.quote == "one\ntwo")
        #expect(split.body == "why?")
    }

    @Test func aPlainMessageHasNoQuote() {
        let split = AgentCitation.split("a > b is true")
        #expect(split.quote == nil)
        #expect(split.body == "a > b is true")
    }

    @Test func aQuoteInTheMiddleIsLeftAlone() {
        let text = "before\n> middle\nafter"
        #expect(AgentCitation.split(text).quote == nil)
    }
}
