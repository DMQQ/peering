import Foundation

extension RemoteTerminal {
    public static let outputLimit = 512 * 1024

    /// How far output may run past its limit before the tail is rebuilt, so that copy is paid once per this many bytes and not once per chunk.
    public static let outputSlack = 64 * 1024

    /// A shell that says something has had its answer, so what it waited for or failed with is over.
    public mutating func receive(
        _ data: Data, limit: Int = RemoteTerminal.outputLimit, slack: Int = RemoteTerminal.outputSlack
    ) {
        output.append(data)
        attention = nil
        failure = nil
        // Cut by rebuilding the buffer, never with `removeFirst`: that moves `Data`'s start index instead of compacting, and keeps the whole stream alive behind a buffer that looks its limit.
        if output.count > limit + slack { trimOutput(keeping: limit) }
    }
}
