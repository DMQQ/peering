/// The model's answers by window. A window not answered yet shows its app's latest answer, not the fixed ranking: a title that
/// changes on its own (a terminal's spinner, a clock) otherwise swapped the row between the two while nobody touched anything.
public struct ActionSuggestionMemory: Sendable {
    private var byWindow: [String: [SuggestedAction]] = [:]
    private var latestByApplication: [String: [SuggestedAction]] = [:]

    public init() {}

    public func hasAnswer(for context: ActionSuggestionContext) -> Bool {
        byWindow[context.cacheKey] != nil
    }

    public mutating func remember(_ answer: [SuggestedAction], for context: ActionSuggestionContext) {
        byWindow[context.cacheKey] = answer
        latestByApplication[context.applicationKey] = answer
    }

    public func suggestions(for context: ActionSuggestionContext) -> [SuggestedAction] {
        byWindow[context.cacheKey]
            ?? latestByApplication[context.applicationKey]
            ?? ActionSuggestionRanking.fallback(for: context)
    }
}
