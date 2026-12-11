import Foundation
import PeeringKit
import os

private let transcriptLog = Logger(subsystem: "pl.dmq.peering.host", category: "terminal-hooks")

/// Reads the end of the transcript a Claude Code hook names, for the words of the turn-finished push.
enum ClaudeTranscriptTail {
    /// Enough for a long final reply and the bookkeeping lines written after it.
    private static let tailBytes: UInt64 = 256 * 1024

    static func lastReply(atPath path: String) -> String? {
        let handle: FileHandle
        do {
            handle = try FileHandle(forReadingFrom: URL(fileURLWithPath: path))
        } catch {
            transcriptLog.error("could not read the Claude transcript for a push: \(error.localizedDescription, privacy: .public)")
            return nil
        }
        defer { try? handle.close() }
        guard let size = try? handle.seekToEnd() else { return nil }
        try? handle.seek(toOffset: size > tailBytes ? size - tailBytes : 0)
        guard let data = try? handle.readToEnd() else { return nil }
        return AgentClaudeSessionFile.lastReply(in: String(decoding: data, as: UTF8.self))
    }
}
