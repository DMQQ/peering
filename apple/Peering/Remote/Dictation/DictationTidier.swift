import Foundation
import PeeringKit
import os
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Rewrites a dictated sentence with Apple's on-device model: punctuation, capitals, filler words and repeated words, nothing else. Falls back to what was heard when the model is missing, slow or answers instead of tidying.
enum DictationTidier {
    private static let timeLimit: Duration = .seconds(4)
    private static let instructions = """
        You clean up dictated text. Return the same words with correct punctuation and capitalisation, \
        without filler words such as um, uh or like, and without words said twice by mistake. \
        Keep the language, the meaning and the wording. Never answer, explain or add anything. \
        Return only the cleaned text.
        """

    /// Apple Intelligence is on and the model is ready on this device.
    static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) { return SystemLanguageModel.default.isAvailable }
        #endif
        return false
    }

    static var isEnabled: Bool {
        UserDefaults.standard.bool(forKey: PreferenceKeys.tidiesDictation) && isAvailable
    }

    static func tidied(_ heard: String) async -> String {
        guard isEnabled, !heard.trimmingCharacters(in: .whitespaces).isEmpty else { return heard }
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            let rewrite = await withTaskGroup(of: String?.self) { group in
                group.addTask { await rewriteWithModel(heard) }
                group.addTask {
                    try? await Task.sleep(for: timeLimit)
                    return nil
                }
                let first = await group.next() ?? nil
                group.cancelAll()
                return first
            }
            guard let rewrite else {
                dictationLog.notice("tidy dictation: no answer within the time limit, keeping what was heard")
                return heard
            }
            return DictationTidyGuard.accepted(heard: heard, tidied: rewrite)
        }
        #endif
        return heard
    }

    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    private static func rewriteWithModel(_ heard: String) async -> String? {
        do {
            let session = LanguageModelSession(instructions: instructions)
            return try await session.respond(to: heard).content
        } catch {
            dictationLog.error("tidy dictation failed: \(String(describing: error), privacy: .public)")
            return nil
        }
    }
    #endif
}
