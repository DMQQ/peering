import RemoteCore
import Testing
@testable import PeeringKit

@Suite("DockLayout")
struct DockLayoutTests {
    private let offered = ["sources", "keys", "trackpad", "escape"]

    @Test("an untouched layout keeps the default order")
    func defaultOrder() {
        #expect(DockLayout().arranged(offered) == offered)
    }

    @Test("moves persist and hidden buttons are left out")
    func movesAndHides() {
        var layout = DockLayout()
        layout.reorder(["escape", "sources", "keys", "trackpad"])
        layout.setShown(false, "keys")
        #expect(layout.arranged(offered) == ["escape", "sources", "trackpad"])
        #expect(layout.ordered(offered) == ["escape", "sources", "keys", "trackpad"])
    }

    @Test("a button added by a later build appears at the end")
    func newButtonsAppear() {
        var layout = DockLayout()
        layout.reorder(["escape", "sources"])
        #expect(layout.arranged(["sources", "escape", "files"]) == ["escape", "sources", "files"])
    }

    @Test("a custom shortcut is offered, and removing it forgets it")
    func customShortcuts() {
        var layout = DockLayout()
        let id = layout.add(label: "Shot", keyCode: 21, modifiers: [.command, .shift])
        #expect(layout.arranged(offered) == offered + [id])
        #expect(layout.shortcut(id)?.modifiers == [.command, .shift])
        layout.setShown(false, id)
        layout.removeShortcut(id)
        #expect(layout.arranged(offered) == offered)
        #expect(layout.hidden.isEmpty)
    }

    @Test("pins are per Mac, and unpinning the last returns to automatic")
    func pins() {
        var layout = DockLayout()
        let safari = DockLayout.PinnedApp(bundleIdentifier: "com.apple.Safari", title: "Safari")
        layout.togglePin(safari, host: "a")
        #expect(layout.pins(host: "a") == [safari])
        #expect(layout.pins(host: "b").isEmpty)
        layout.togglePin(safari, host: "a")
        #expect(layout.pinned["a"] == nil)
    }

    @Test("survives a round trip through its stored text, and unreadable text is a fresh layout")
    func stored() {
        var layout = DockLayout()
        _ = layout.add(label: "A", keyCode: 0, modifiers: [.command])
        layout.showsAppActions = false
        #expect(DockLayout(stored: layout.stored) == layout)
        #expect(DockLayout(stored: "nonsense") == DockLayout())
    }
}
