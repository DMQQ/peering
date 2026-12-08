import CoreGraphics
import Foundation
import PeeringKit
import Vision
import os

nonisolated private let screenTextLog = Logger(subsystem: "pl.dmq.peering", category: "screen-text")

/// Reads the text in a frame of the Mac's screen on the phone, then finds what is worth copying: by rule first, and with the on-device model for anything the rules cannot name.
enum ScreenTextReader {
    private static let modelTimeLimit: Duration = .seconds(5)

    struct Reading: Sendable {
        let lines: [String]
        let items: [ScreenTextItem]
    }

    static func read(_ image: CGImage) async -> Reading {
        let lines = await recognisedLines(in: image)
        return Reading(lines: lines, items: ScreenTextExtractor.items(fromLines: lines))
    }

    /// Extra items from the model, each checked to be on the screen; empty without a model.
    static func modelItems(for reading: Reading) async -> [ScreenTextItem] {
        guard !reading.lines.isEmpty else { return [] }
        let answer = await OnDeviceModel.text(
            instructions: ScreenTextModelPrompt.instructions,
            prompt: ScreenTextModelPrompt.prompt(lines: reading.lines),
            timeLimit: modelTimeLimit
        )
        guard let answer else { return [] }
        return ScreenTextModelPrompt.accepted(answer, lines: reading.lines, existing: reading.items)
    }

    /// Off the main thread: accurate recognition of a full Mac frame takes most of a second.
    private static func recognisedLines(in image: CGImage) async -> [String] {
        await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = false
            do {
                try VNImageRequestHandler(cgImage: image).perform([request])
            } catch {
                screenTextLog.error("text recognition failed: \(String(describing: error), privacy: .public)")
                return []
            }
            return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        }.value
    }
}
