import Testing

@testable import PeeringKit

@Suite struct AgentFolderListingMatchTests {
    @Test func aLateListingOfTheFolderAboveDoesNotAnswerTheDeeperPage() {
        #expect(!AgentFolderPath.listing("/Users/me/Desktop", answers: "/Users/me/Desktop/app", home: "/Users/me"))
    }

    @Test func theListingOfTheRequestedFolderAnswersIt() {
        #expect(AgentFolderPath.listing("/Users/me/Desktop/app", answers: "/Users/me/Desktop/app", home: "/Users/me"))
    }

    @Test func theHomePageTakesOnlyTheHomeListing() {
        #expect(AgentFolderPath.listing("/Users/me", answers: nil, home: "/Users/me"))
        #expect(!AgentFolderPath.listing("/Users/me/Desktop", answers: nil, home: "/Users/me"))
    }

    @Test func beforeHomeIsKnownTheHomePageTakesAUserFolderOnly() {
        #expect(AgentFolderPath.listing("/Users/me", answers: nil, home: nil))
        #expect(!AgentFolderPath.listing("/Users/me/Desktop", answers: nil, home: nil))
    }
}

@Suite("A listing answers the page that asked, however the Mac wrote the path")
struct AgentFolderListingSpellingTests {
    @Test("a trailing slash and the private prefix do not make a reply a stranger")
    func standardisedSpellings() {
        #expect(AgentFolderPath.listing("/tmp/work", answers: "/private/tmp/work", home: "/Users/a"))
        #expect(AgentFolderPath.listing("/Users/a/Code", answers: "/Users/a/Code/", home: "/Users/a"))
    }

    @Test("a decomposed name answers the precomposed one")
    func unicodeForms() {
        let decomposed = "/Users/a/Za\u{17C}\u{F3}\u{142}\u{107}".decomposedStringWithCanonicalMapping
        #expect(AgentFolderPath.listing(decomposed, answers: "/Users/a/Za\u{17C}\u{F3}\u{142}\u{107}", home: "/Users/a"))
    }

    @Test("a different folder is still a different folder")
    func strangersStayStrangers() {
        #expect(!AgentFolderPath.listing("/Users/a/Code", answers: "/Users/a/Code2", home: "/Users/a"))
        #expect(!AgentFolderPath.listing("/privateer", answers: "/private", home: "/Users/a"))
    }
}
