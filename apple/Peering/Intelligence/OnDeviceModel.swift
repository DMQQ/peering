import Foundation
import os
#if canImport(FoundationModels)
import FoundationModels
#endif

nonisolated private let onDeviceModelLog = Logger(subsystem: "pl.dmq.peering", category: "on-device-model")

/// Apple's on-device language model, asked with a time limit. Every caller treats `nil` as "no answer" and keeps working without it.
enum OnDeviceModel {
    /// Apple Intelligence is on and the model is ready on this device.
    static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) { return SystemLanguageModel.default.availability == .available }
        #endif
        return false
    }

    /// The first of `work` and the limit; the loser is cancelled.
    static func withTimeLimit<Value: Sendable>(_ limit: Duration, _ work: @escaping @Sendable () async -> Value?) async -> Value? {
        await withTaskGroup(of: Value?.self) { group in
            group.addTask { await work() }
            group.addTask {
                try? await Task.sleep(for: limit)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }

    /// A plain text answer, or `nil` when the model is missing, fails or runs past `timeLimit`.
    static func text(instructions: String, prompt: String, timeLimit: Duration) async -> String? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), isAvailable {
            return await withTimeLimit(timeLimit) {
                do {
                    let session = LanguageModelSession(instructions: instructions)
                    return try await session.respond(to: prompt).content
                } catch {
                    onDeviceModelLog.error("model failed: \(String(describing: error), privacy: .public)")
                    return nil
                }
            }
        }
        #endif
        return nil
    }
}
