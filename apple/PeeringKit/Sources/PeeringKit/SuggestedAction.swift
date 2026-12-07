import Foundation
import RemoteCore

/// One key press the phone may suggest for the Mac's frontmost app. The model only ever names an ``id``; the keystroke always comes from here.
public struct SuggestedAction: Sendable, Hashable, Identifiable {
    public let id: String
    public let title: String
    /// What the model reads to choose it, in plain English whatever the phone's language.
    public let purpose: String
    public let symbol: String
    public let keyCode: UInt16
    public let modifiers: Modifiers

    public init(id: String, title: String, purpose: String, symbol: String, keyCode: UInt16, modifiers: Modifiers) {
        self.id = id
        self.title = title
        self.purpose = purpose
        self.symbol = symbol
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    init(_ action: ApplicationAction) {
        self.init(id: action.id, title: action.label, purpose: action.detail, symbol: "command", keyCode: action.keyCode, modifiers: action.modifiers)
    }
}

/// Every action a suggestion may name: the general Mac shortcuts plus the per-app ones in ``ApplicationActions``.
public enum SuggestedActionCatalog {
    public static var general: [SuggestedAction] {
        [
            SuggestedAction(id: "general.copy", title: String(localized: "Copy"), purpose: "Copy the selection", symbol: "doc.on.doc", keyCode: 8, modifiers: .command),
            SuggestedAction(id: "general.paste", title: String(localized: "Paste"), purpose: "Paste", symbol: "doc.on.clipboard", keyCode: 9, modifiers: .command),
            SuggestedAction(id: "general.cut", title: String(localized: "Cut"), purpose: "Cut the selection", symbol: "scissors", keyCode: 7, modifiers: .command),
            SuggestedAction(id: "general.undo", title: String(localized: "Undo"), purpose: "Undo", symbol: "arrow.uturn.backward", keyCode: 6, modifiers: .command),
            SuggestedAction(id: "general.redo", title: String(localized: "Redo"), purpose: "Redo", symbol: "arrow.uturn.forward", keyCode: 6, modifiers: [.command, .shift]),
            SuggestedAction(id: "general.selectall", title: String(localized: "Select all"), purpose: "Select everything", symbol: "selection.pin.in.out", keyCode: 0, modifiers: .command),
            SuggestedAction(id: "general.save", title: String(localized: "Save"), purpose: "Save the document", symbol: "square.and.arrow.down", keyCode: 1, modifiers: .command),
            SuggestedAction(id: "general.find", title: String(localized: "Find"), purpose: "Find text", symbol: "magnifyingglass", keyCode: 3, modifiers: .command),
            SuggestedAction(id: "general.newtab", title: String(localized: "New tab"), purpose: "Open a new tab", symbol: "plus.square.on.square", keyCode: 17, modifiers: .command),
            SuggestedAction(id: "general.reopentab", title: String(localized: "Reopen tab"), purpose: "Reopen the last closed tab", symbol: "arrow.counterclockwise", keyCode: 17, modifiers: [.command, .shift]),
            SuggestedAction(id: "general.close", title: String(localized: "Close"), purpose: "Close the tab or window", symbol: "xmark.square", keyCode: 13, modifiers: .command),
            SuggestedAction(id: "general.newwindow", title: String(localized: "New window"), purpose: "Open a new window or document", symbol: "macwindow.badge.plus", keyCode: 45, modifiers: .command),
            SuggestedAction(id: "general.reload", title: String(localized: "Reload"), purpose: "Reload the page", symbol: "arrow.clockwise", keyCode: 15, modifiers: .command),
            SuggestedAction(id: "general.quit", title: String(localized: "Quit"), purpose: "Quit the app", symbol: "power", keyCode: 12, modifiers: .command),
            SuggestedAction(id: "general.spotlight", title: String(localized: "Spotlight"), purpose: "Search the Mac with Spotlight", symbol: "magnifyingglass.circle", keyCode: 49, modifiers: .command),
            SuggestedAction(id: "general.missioncontrol", title: String(localized: "Mission Control"), purpose: "Show all windows", symbol: "rectangle.3.group", keyCode: 126, modifiers: .control),
            SuggestedAction(id: "general.screenshot", title: String(localized: "Screenshot"), purpose: "Take a screenshot of an area", symbol: "camera.viewfinder", keyCode: 21, modifiers: [.command, .shift]),
        ]
    }

    /// The general actions first, then each app's; an app's row never displaces a general one with the same id.
    public static var all: [SuggestedAction] {
        var seen = Set<String>()
        let applications = ApplicationActions.known.sorted { $0.bundleID < $1.bundleID }.flatMap(\.actions).map(SuggestedAction.init)
        return (general + applications).filter { seen.insert($0.id).inserted }
    }

    /// The actions the model may choose from for one app: the general ones and that app's own.
    public static func offered(forBundleID bundleID: String?) -> [SuggestedAction] {
        general + (ApplicationActions.profile(forBundleID: bundleID)?.actions.map(SuggestedAction.init) ?? [])
    }
}
