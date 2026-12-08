import Testing
@testable import PeeringKit

@Suite struct SideKeyChoiceTests {
    private let find = SuggestedAction(id: "general.find", title: "Find", purpose: "", symbol: "", keyCode: 3, modifiers: .command)

    @Test func browserKeepsBack() {
        #expect(SideKeyChoice.action(forBundleID: "com.apple.Safari") == nil)
    }

    @Test func videoPlayerGetsPlayPause() {
        #expect(SideKeyChoice.action(forBundleID: "org.videolan.vlc")?.id == "side.playpause")
    }

    @Test func editorGetsUndoByPrefix() {
        #expect(SideKeyChoice.action(forBundleID: "com.jetbrains.intellij")?.id == "general.undo")
    }

    @Test func terminalGetsInterrupt() {
        #expect(SideKeyChoice.action(forBundleID: "com.googlecode.iterm2")?.id == "side.interrupt")
    }

    @Test func unknownAppKeepsBack() {
        #expect(SideKeyChoice.action(forBundleID: "com.example.unknown") == nil)
        #expect(SideKeyChoice.action(forBundleID: nil) == nil)
    }

    @Test func orbitLeadsWithTheAppKeyAndSkipsRepeatedKeystrokes() {
        let undo = SuggestedAction(id: "general.undo", title: "Undo", purpose: "", symbol: "", keyCode: 6, modifiers: .command)
        let copy = SuggestedAction(id: "general.copy", title: "Copy", purpose: "", symbol: "", keyCode: 8, modifiers: .command)
        let orbit = SideKeyChoice.orbit(forBundleID: "com.apple.TextEdit", fallback: [undo, copy, find, undo], count: 3)
        #expect(orbit.map(\.id) == ["general.undo", "general.copy", "general.find"])
    }

    @Test func orbitForAnUnknownAppStartsWithBack() {
        let orbit = SideKeyChoice.orbit(forBundleID: "com.example.unknown", fallback: [find], count: 3)
        #expect(orbit.map(\.id) == ["side.back", "general.find"])
    }

    @Test func orbitIsTheSameEveryTimeForTheSameApp() {
        let first = SideKeyChoice.orbit(forBundleID: "com.apple.Terminal", fallback: [find], count: 5)
        let second = SideKeyChoice.orbit(forBundleID: "com.apple.Terminal", fallback: [find], count: 5)
        #expect(first == second)
    }
}
