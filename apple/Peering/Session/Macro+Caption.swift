import Foundation

extension Macro {
    /// What the keystroke does, under its keys on the button: a glyph alone does not say it. Nil for a macro the user made.
    var caption: String? {
        Self.captions[id]
    }

    private static let captions: [String: String] = [
        "copy": String(localized: "Copy"), "paste": String(localized: "Paste"), "cut": String(localized: "Cut"),
        "select-all": String(localized: "Select all"), "undo": String(localized: "Undo"), "redo": String(localized: "Redo"),
        "save": String(localized: "Save"), "find": String(localized: "Find"), "new": String(localized: "New"),
        "open": String(localized: "Open"), "print": String(localized: "Print"), "new-tab": String(localized: "New tab"),
        "reopen-tab": String(localized: "Reopen tab"), "reload": String(localized: "Reload"), "address": String(localized: "Address bar"),
        "back": String(localized: "Back"), "forward": String(localized: "Forward"), "zoom-in": String(localized: "Zoom in"),
        "zoom-out": String(localized: "Zoom out"), "zoom-reset": String(localized: "Actual size"), "close": String(localized: "Close"),
        "quit": String(localized: "Quit"), "hide": String(localized: "Hide"), "minimise": String(localized: "Minimise"),
        "next-window": String(localized: "Next window"), "preferences": String(localized: "Settings"), "appswitch": String(localized: "Switch app"),
        "spotlight": String(localized: "Spotlight"), "screenshot": String(localized: "Screenshot"), "escape": String(localized: "Escape"),
        "return": String(localized: "Return"), "ctrl-c": String(localized: "Interrupt"), "ctrl-z": String(localized: "Suspend"),
        "ctrl-d": String(localized: "End input"), "ctrl-l": String(localized: "Clear"), "ctrl-a": String(localized: "Line start"),
        "ctrl-e": String(localized: "Line end"), "ctrl-r": String(localized: "Search history"),
    ]
}
