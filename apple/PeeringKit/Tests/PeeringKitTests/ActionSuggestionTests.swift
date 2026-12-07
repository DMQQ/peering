import Testing

@testable import PeeringKit
import RemoteCore

struct ActionSuggestionTests {
    private let xcode = ActionSuggestionContext(applicationName: "Xcode", bundleID: "com.apple.dt.Xcode", windowTitle: "Peering.xcodeproj", isTyping: false)

    @Test func catalogIDsAreUnique() {
        let ids = SuggestedActionCatalog.all.map(\.id)
        #expect(Set(ids).count == ids.count)
    }

    @Test func inventedAndRepeatedIDsAreDropped() {
        let offered = SuggestedActionCatalog.offered(forBundleID: "com.apple.dt.Xcode")
        let accepted = ActionSuggestionRanking.accepted(["xcode.build", "rm.rf", " general.copy ", "xcode.build"], offered: offered)
        #expect(accepted.map(\.id) == ["xcode.build", "general.copy"])
    }

    @Test func anotherAppsActionIsNotAccepted() {
        let offered = SuggestedActionCatalog.offered(forBundleID: "com.apple.dt.Xcode")
        #expect(ActionSuggestionRanking.accepted(["terminal.interrupt"], offered: offered).isEmpty)
    }

    @Test func answerIsCappedAtSix() {
        let ids = SuggestedActionCatalog.general.map(\.id)
        #expect(ActionSuggestionRanking.accepted(ids, offered: SuggestedActionCatalog.general).count == 6)
    }

    @Test func fallbackLeadsWithTheAppsOwnShortcuts() {
        let ids = ActionSuggestionRanking.fallback(for: xcode).map(\.id)
        #expect(ids.prefix(2) == ["xcode.build", "xcode.run"])
        #expect(ids.count == 6)
    }

    @Test func fallbackForTypingInAnUnknownAppStartsWithPaste() {
        let context = ActionSuggestionContext(applicationName: "Notes", bundleID: "com.apple.Notes", windowTitle: nil, isTyping: true)
        #expect(ActionSuggestionRanking.fallback(for: context).first?.id == "general.paste")
    }

    @Test func cacheKeyIgnoresCountsAndLaterWords() {
        let first = ActionSuggestionContext(applicationName: "Mail", bundleID: "com.apple.mail", windowTitle: "Inbox (12 unread) work", isTyping: false)
        let second = ActionSuggestionContext(applicationName: "Mail", bundleID: "com.apple.mail", windowTitle: "Inbox (3 unread) home", isTyping: false)
        #expect(first.cacheKey == second.cacheKey)
        #expect(first.cacheKey != xcode.cacheKey)
    }

    @Test func promptNamesTheWindowAndListsOnlyOfferedIDs() {
        let prompt = xcode.prompt(offering: SuggestedActionCatalog.offered(forBundleID: xcode.bundleID))
        #expect(prompt.contains("Window title: Peering.xcodeproj"))
        #expect(prompt.contains("xcode.build: Build"))
        #expect(!prompt.contains("terminal.interrupt"))
    }

    @Test func blankTitleIsLeftOutOfThePrompt() {
        let context = ActionSuggestionContext(applicationName: "Finder", bundleID: nil, windowTitle: "  ", isTyping: false)
        #expect(!context.prompt(offering: []).contains("Window title"))
    }

    @Test func orderingPutsSuggestionsFirstWithoutRepeatingAKeystroke() {
        let general = SuggestedActionCatalog.general
        let suggested = ActionSuggestionRanking.accepted(["general.save"], offered: general)
        let ordered = ActionSuggestionRanking.ordered(suggested: suggested, then: general)
        #expect(ordered.first?.id == "general.save")
        #expect(ordered.count == general.count)
    }
}
