import Testing

@testable import PeeringKit

@Suite("Action suggestion memory")
struct ActionSuggestionMemoryTests {
    private func terminal(_ title: String, typing: Bool = false) -> ActionSuggestionContext {
        ActionSuggestionContext(applicationName: "Terminal", bundleID: "com.apple.Terminal", windowTitle: title, isTyping: typing)
    }

    private var answer: [SuggestedAction] {
        Array(SuggestedActionCatalog.general.prefix(2))
    }

    @Test("a spinner glyph in the title does not change the cache key")
    func spinnerSharesTheKey() {
        #expect(terminal("✳ Fix the build").cacheKey == terminal("✶ Fix the build").cacheKey)
    }

    @Test("a window not answered yet shows the app's latest answer, not the fixed ranking")
    func newWindowKeepsTheAppsAnswer() {
        var memory = ActionSuggestionMemory()
        memory.remember(answer, for: terminal("build"))
        #expect(memory.suggestions(for: terminal("deploy")) == answer)
        #expect(!memory.hasAnswer(for: terminal("deploy")))
    }

    @Test("an answer for idle browsing is not shown while typing")
    func typingIsItsOwnApplicationState() {
        var memory = ActionSuggestionMemory()
        memory.remember(answer, for: terminal("build"))
        let typing = terminal("build", typing: true)
        #expect(memory.suggestions(for: typing) == ActionSuggestionRanking.fallback(for: typing))
    }

    @Test("with no answer at all the fixed ranking is shown")
    func emptyMemoryFallsBack() {
        let context = terminal("build")
        #expect(ActionSuggestionMemory().suggestions(for: context) == ActionSuggestionRanking.fallback(for: context))
    }
}
