import Foundation
import Observation
import PeeringKit
import RemoteCore

/// The on-device model's help in the terminal: why the last command failed, and a command written from plain words. Silent when Apple Intelligence is unavailable.
@MainActor @Observable
final class TerminalAssistant {
    static let shared = TerminalAssistant()

    private static let timeLimit: Duration = .seconds(8)

    private(set) var explanations: [UUID: TerminalAssist.FailureExplanation] = [:]
    private(set) var isWritingCommand = false

    static var isAvailable: Bool { OnDeviceModel.isAvailable }

    func explainFailure(of terminal: RemoteTerminal, command: String?, exitStatus: Int32, platform: HostPlatform) {
        guard Self.isAvailable else { return }
        let lines = terminal.screen.visible
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let prompt = TerminalAssist.failurePrompt(command: command, exitStatus: exitStatus, outputLines: lines, platform: platform)
        let id = terminal.id
        Task {
            guard let answer = await OnDeviceModel.text(
                instructions: TerminalAssist.failureInstructions, prompt: prompt, timeLimit: Self.timeLimit
            ), let explanation = TerminalAssist.explanation(from: answer) else { return }
            explanations[id] = explanation
        }
    }

    func dismissExplanation(for id: UUID) {
        explanations[id] = nil
    }

    /// `nil` when the model has no command to offer; the caller keeps the user's words in the field.
    func command(forRequest request: String, platform: HostPlatform) async -> String? {
        guard Self.isAvailable, !isWritingCommand else { return nil }
        isWritingCommand = true
        defer { isWritingCommand = false }
        let answer = await OnDeviceModel.text(
            instructions: TerminalAssist.wordsInstructions,
            prompt: TerminalAssist.wordsPrompt(request: request, platform: platform),
            timeLimit: Self.timeLimit
        )
        return answer.flatMap(TerminalAssist.command(from:))
    }
}
