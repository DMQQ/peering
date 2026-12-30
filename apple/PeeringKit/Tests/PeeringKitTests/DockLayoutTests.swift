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

    @Test("four arrows arranged before they were one button become it, where the first of them stood")
    func joinsTheArrows() {
        var old = DockLayout()
        old.reorder(["escape", "down", "keys", "left", "up", "right"])
        old.setShown(false, "left")
        let layout = DockLayout(stored: old.stored)
        #expect(layout.arranged(["keys", "arrows", "escape"]) == ["escape", "arrows", "keys"])
        #expect(DockLayout(stored: layout.stored) == layout)
    }

    @Test("the arrows stay out of a dock that had hidden all four")
    func keepsHiddenArrowsHidden() {
        var old = DockLayout()
        for arrow in ["left", "up", "down", "right"] { old.setShown(false, arrow) }
        var layout = DockLayout(stored: old.stored)
        #expect(layout.arranged(["keys", "arrows"]) == ["keys"])
        layout.setShown(true, "arrows")
        #expect(DockLayout(stored: layout.stored).arranged(["keys", "arrows"]) == ["keys", "arrows"])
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

    /// Written out by hand: a renamed or added key would pass a round trip and still reset every dock on update.
    @Test("text stored by a shipped build is read back whole")
    func storedByAShippedBuild() {
        let layout = DockLayout(stored: """
        {"order":["escape","custom:1","sources"],"hidden":["keys"],
         "shortcuts":[{"id":"custom:1","label":"Shot","keyCode":21,"modifiers":1179648}],
         "pinned":{"mac-1":[{"bundleIdentifier":"com.apple.Safari","title":"Safari"}]},
         "showsAppActions":false}
        """)
        #expect(layout.arranged(offered) == ["escape", "custom:1", "sources", "trackpad"])
        #expect(layout.shortcut("custom:1")?.label == "Shot")
        #expect(layout.shortcut("custom:1")?.keyCode == 21)
        #expect(layout.shortcut("custom:1")?.modifiers == [.command, .shift])
        #expect(layout.pins(host: "mac-1") == [DockLayout.PinnedApp(bundleIdentifier: "com.apple.Safari", title: "Safari")])
        #expect(!layout.showsAppActions)
    }
}
