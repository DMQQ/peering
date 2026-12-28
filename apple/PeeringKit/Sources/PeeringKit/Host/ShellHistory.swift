import Foundation

/// What a shell has printed, kept so a phone that lists its shells later can draw the screen again: the newest part while it runs, and only the tail that shows how it ended once it has exited.
///
/// Pure. The caller holds its own lock around each call.
public struct ShellHistory: Sendable, Equatable {
    public static let maximumBytes = 512 * 1024
    /// How far past the maximum it may grow before it is cut back, so the cut is not paid on every read.
    public static let slackBytes = 64 * 1024
    public static let exitedBytes = 8 * 1024

    private let maximumBytes: Int
    private let slackBytes: Int
    private let exitedBytes: Int
    public private(set) var bytes = Data()

    public init(
        maximumBytes: Int = ShellHistory.maximumBytes,
        slackBytes: Int = ShellHistory.slackBytes,
        exitedBytes: Int = ShellHistory.exitedBytes
    ) {
        self.maximumBytes = maximumBytes
        self.slackBytes = slackBytes
        self.exitedBytes = exitedBytes
    }

    public mutating func append(_ data: Data) {
        bytes.append(data)
        guard bytes.count > maximumBytes + slackBytes else { return }
        // Rebound, not `removeFirst`, which keeps the whole stream alive behind a moved start index.
        bytes = Data(bytes.dropFirst(bytes.count - maximumBytes))
    }

    /// An exited shell can never add to what it said, so it keeps the end and gives the rest back.
    public mutating func exited() {
        bytes = Data(bytes.suffix(exitedBytes))
    }
}
