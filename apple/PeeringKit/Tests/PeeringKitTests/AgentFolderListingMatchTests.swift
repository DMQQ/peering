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
