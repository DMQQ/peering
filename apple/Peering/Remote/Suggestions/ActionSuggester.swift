import Foundation
import Observation
import PeeringKit
import os
#if canImport(FoundationModels)
import FoundationModels
#endif

nonisolated private let suggestionLog = Logger(subsystem: "pl.dmq.peering", category: "suggestions")

/// Picks shortcuts for the Mac's frontmost app with Apple's on-device model, and the fixed ranking in ``ActionSuggestionRanking`` until it answers or where there is no model.
@MainActor @Observable
final class ActionSuggester {
    static let shared = ActionSuggester()

    private static let settleTime: Duration = .milliseconds(600)
    private static let timeLimit: Duration = .seconds(3)

    private var answers: [String: [SuggestedAction]] = [:]

    static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: PreferenceKeys.suggestsActions) as? Bool ?? true
    }

    func suggestions(for context: ActionSuggestionContext) -> [SuggestedAction] {
        answers[context.cacheKey] ?? ActionSuggestionRanking.fallback(for: context)
    }

    /// Call from `.task(id:)`: a switch away cancels the wait, so only an app that stays frontmost reaches the model.
    func refresh(_ context: ActionSuggestionContext) async {
        guard Self.isEnabled, Self.modelIsAvailable, answers[context.cacheKey] == nil else { return }
        do { try await Task.sleep(for: Self.settleTime) } catch { return }
        let offered = SuggestedActionCatalog.offered(forBundleID: context.bundleID)
        guard let ids = await Self.askModel(context.prompt(offering: offered)) else { return }
        let accepted = ActionSuggestionRanking.accepted(ids, offered: offered)
        suggestionLog.debug("suggested \(accepted.count) of \(ids.count) for \(context.windowTitle ?? "", privacy: .private)")
        guard !accepted.isEmpty else { return }
        answers[context.cacheKey] = accepted
    }

    private static var modelIsAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) { return SystemLanguageModel.default.availability == .available }
        #endif
        return false
    }

    private static func askModel(_ prompt: String) async -> [String]? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            return await withTaskGroup(of: [String]?.self) { group in
                group.addTask { await respond(to: prompt) }
                group.addTask {
                    try? await Task.sleep(for: timeLimit)
                    return nil
                }
                let first = await group.next() ?? nil
                group.cancelAll()
                return first
            }
        }
        #endif
        return nil
    }

    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    @Generable
    struct Choice {
        @Guide(description: "Action ids copied exactly from the list, most useful first", .maximumCount(6))
        var ids: [String]
    }

    @available(iOS 26.0, *)
    private nonisolated static func respond(to prompt: String) async -> [String]? {
        do {
            let session = LanguageModelSession(instructions: ActionSuggestionContext.instructions)
            return try await session.respond(to: prompt, generating: Choice.self).content.ids
        } catch {
            suggestionLog.error("suggestion failed: \(String(describing: error), privacy: .public)")
            return nil
        }
    }
    #endif
}
