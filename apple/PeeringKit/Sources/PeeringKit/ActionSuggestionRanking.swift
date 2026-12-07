import Foundation
import RemoteCore

/// Turns a model's answer, or no answer, into the actions to show.
public enum ActionSuggestionRanking {
    /// Keeps the ids that name an offered action, once each, in the model's order. Anything invented is dropped.
    public static func accepted(_ ids: [String], offered: [SuggestedAction]) -> [SuggestedAction] {
        var seen = Set<String>()
        let byID = Dictionary(offered.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return ids
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .compactMap { id in seen.insert(id).inserted ? byID[id] : nil }
            .prefix(ActionSuggestionContext.maximumCount)
            .map { $0 }
    }

    /// The answer without a model: the app's own shortcuts first, then the general ones that suit typing or browsing.
    public static func fallback(for context: ActionSuggestionContext) -> [SuggestedAction] {
        let applicationIDs = ApplicationActions.profile(forBundleID: context.bundleID)?.actions.prefix(4).map(\.id) ?? []
        let generalIDs = context.isTyping
            ? ["general.paste", "general.copy", "general.undo", "general.selectall", "general.find", "general.save"]
            : ["general.find", "general.newtab", "general.copy", "general.paste", "general.close", "general.undo"]
        return accepted(applicationIDs + generalIDs, offered: SuggestedActionCatalog.offered(forBundleID: context.bundleID))
    }

    /// The suggested actions first, then the rest of `others` that are not the same keystroke.
    public static func ordered(suggested: [SuggestedAction], then others: [SuggestedAction]) -> [SuggestedAction] {
        let taken = Set(suggested.map(\.keystroke))
        return suggested + others.filter { !taken.contains($0.keystroke) }
    }
}

extension SuggestedAction {
    struct Keystroke: Hashable {
        let keyCode: UInt16
        let modifiers: Modifiers
    }

    var keystroke: Keystroke { Keystroke(keyCode: keyCode, modifiers: modifiers) }
}
