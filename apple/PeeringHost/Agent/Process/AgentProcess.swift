import Darwin
import Foundation
import PeeringKit
import os

final class AgentProcess: @unchecked Sendable {
    struct Launch {
        /// `codex exec` hangs on an open stdin pipe, so it gets /dev/null; Claude needs the pipe.
        enum Input {
            case pipe
            case null
        }

        let binary: String
        let arguments: [String]
        let directory: URL
        let environment: [String: String]
        var input: Input = .pipe
    }

    var onLine: (@Sendable (String) -> Void)?
    var onStderrLine: (@Sendable (String) -> Void)?
    var onExit: (@Sendable (Int32) -> Void)?
    /// A line passed the size ceiling and was dropped.
    var onDiscardedLine: (@Sendable () -> Void)?

    private enum Stream: Hashable {
        case stdout
        case stderr
    }

    private var process: GroupProcess?  // guarded by lock
    private let stdinPipe = Pipe()
    private let stdoutPipe = Pipe()
    private let stderrPipe = Pipe()
    private let writeQueue = DispatchQueue(label: "pl.dmq.peering.host.agent.stdin")
    private let lock = NSLock()
    private var buffers: [Stream: Data] = [:]
    private var dropping: Set<Stream> = []
    private(set) var isRunning = false
    /// A process started with no stdin pipe has nothing to close, so stopping it is a signal straight away.
    private var closesInputToStop = true
    private var stopRequested = false  // guarded by lock

    /// Ceiling so a malformed stream cannot grow the buffer without bound.
    private static let maximumLineBytes = 16 * 1024 * 1024

    init() {
        // A CLI that has died between prompts would raise SIGPIPE on the next write and take the host down; with this the write throws.
        _ = fcntl(stdinPipe.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
    }

    // MARK: - Launching

    /// False when nothing was launched, because nobody is left to end it: ``stop()`` came first (a launch still resolving its binary when its chat was closed), or quit has begun.
    @discardableResult
    func start(_ launch: Launch) throws -> Bool {
        guard lock.withLock({ !stopRequested }), Self.running.withLock({ $0.acceptsLaunches }) else {
            agentLog.notice("agent process not started: it was stopped first, or the host is quitting")
            return false
        }
        closesInputToStop = launch.input == .pipe
        watch(stdoutPipe, as: .stdout)
        watch(stderrPipe, as: .stderr)

        // Before the launch: a child that dies at once has already cleared this by the time it returns.
        lock.withLock { isRunning = true }
        do {
            let child = try GroupProcess.launch(
                executable: launch.binary,
                arguments: launch.arguments,
                directory: launch.directory,
                environment: launch.environment,
                standardInput: launch.input == .pipe ? stdinPipe.fileHandleForReading : nil,
                standardOutput: stdoutPipe.fileHandleForWriting,
                standardError: stderrPipe.fileHandleForWriting
            ) { [weak self] status in
                guard let self else { return }
                self.drain()
                self.lock.withLock { self.isRunning = false }
                self.onExit?(status)
            }
            lock.withLock { process = child }
            let kept = Self.running.withLock { $0.started(child, hasExited: \.hasExited) }
            if !kept { child.terminateGroup() }
        } catch {
            lock.withLock { isRunning = false }
            throw error
        }
        // The parent's copies of the child's ends: left open, EOF never arrives.
        try? stdinPipe.fileHandleForReading.close()
        try? stdoutPipe.fileHandleForWriting.close()
        try? stderrPipe.fileHandleForWriting.close()
        return true
    }

    /// Closes stdin first (stream-json CLIs exit on EOF), then signals the whole process group: signalling the child alone leaves its tool calls and servers running.
    func stop() {
        lock.withLock { stopRequested = true }
        if closesInputToStop { try? stdinPipe.fileHandleForWriting.close() }
        let grace: TimeInterval = closesInputToStop ? 3 : 0
        // The child is held strongly: the owner drops this object right after stop(), and a CLI that ignored the EOF was then never signalled.
        let child = launched
        DispatchQueue.global().asyncAfter(deadline: .now() + grace) { [weak self] in
            // Nil above when stop() came before the launch had finished.
            guard let child = child ?? self?.launched, !child.hasExited else { return }
            child.terminateGroup(escalatingAfter: 5)
        }
    }

    private var launched: GroupProcess? { lock.withLock { process } }

    /// Every CLI started and not yet seen to exit, whichever chat owns it.
    private static let running = OSAllocatedUnfairLock(initialState: RunningProcesses<GroupProcess>())

    /// Quit only: SIGTERM to every CLI's group at once. stop() signals after a grace, on a timer that never fires in a process on its way out, which left the CLIs and their tool calls running.
    /// Nothing starts after it: a per-turn chat answered its ended turn with its next queued message, in a new process nobody was left to end.
    static func terminateAllForQuit() {
        for child in running.withLock({ $0.beginQuit() }) where !child.hasExited { child.terminateGroup() }
    }

    // MARK: - Writing

    /// Serial queue so two prompts cannot interleave into one line.
    func write(line: String) {
        let data = Data(line.utf8) + [0x0A]
        writeQueue.async { [weak self] in
            guard let self else { return }
            do {
                try self.stdinPipe.fileHandleForWriting.write(contentsOf: data)
            } catch {
                Analytics.failed(error, in: .agent)
                agentLog.error("agent stdin write failed · \(String(describing: error), privacy: .public)")
            }
        }
    }

    // MARK: - Reading

    /// An empty read is EOF, and a handler left in place after it fires in a tight loop until the process is reaped.
    private func watch(_ pipe: Pipe, as stream: Stream) {
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else {
                handle.readabilityHandler = nil
                return
            }
            self?.receive(data, from: stream)
        }
    }

    private func receive(_ data: Data, from stream: Stream) {
        var lines: [String] = []
        var droppedAnOversizedLine = false
        lock.withLock {
            var buffer = buffers[stream] ?? Data()
            var rest = data
            if dropping.contains(stream) {
                guard let newline = rest.firstIndex(of: 0x0A) else { return }
                dropping.remove(stream)
                rest = rest[rest.index(after: newline)...]
            }
            buffer.append(rest)

            while let newline = buffer.firstIndex(of: 0x0A) {
                let line = buffer[buffer.startIndex..<newline]
                buffer.removeSubrange(buffer.startIndex...newline)
                // Decoded after the join, never before: a multi-byte scalar split across two reads
                // is one character here and garbage if each half is decoded alone.
                lines.append(String(decoding: line, as: UTF8.self))
            }
            if buffer.count > Self.maximumLineBytes {
                buffer.removeAll(keepingCapacity: true)
                dropping.insert(stream)
                droppedAnOversizedLine = true
            }
            buffers[stream] = buffer
        }
        for line in lines where !line.isEmpty {
            hand(line, from: stream)
        }
        if droppedAnOversizedLine {
            onDiscardedLine?()
        }
    }

    private func drain() {
        var lines: [(String, Stream)] = []
        // Handlers go first so nothing reads the pipe while the remainder is taken.
        stdoutPipe.fileHandleForReading.readabilityHandler = nil
        stderrPipe.fileHandleForReading.readabilityHandler = nil
        lock.withLock {
            for stream in [Stream.stdout, .stderr] {
                let handle = stream == .stdout ? stdoutPipe.fileHandleForReading : stderrPipe.fileHandleForReading
                var buffer = buffers[stream] ?? Data()
                buffer.append(Self.takeWhatIsThere(from: handle))
                while let newline = buffer.firstIndex(of: 0x0A) {
                    let line = buffer[buffer.startIndex..<newline]
                    buffer.removeSubrange(buffer.startIndex...newline)
                    lines.append((String(decoding: line, as: UTF8.self), stream))
                }
                if !buffer.isEmpty {
                    lines.append((String(decoding: buffer, as: UTF8.self), stream))
                }
                buffers[stream] = Data()
            }
        }
        for (line, stream) in lines where !line.isEmpty {
            hand(line, from: stream)
        }
    }

    /// Not `readDataToEndOfFile`: a grandchild the CLI started can hold the pipe open after the CLI is gone, and waiting for its EOF would swallow the exit.
    private static func takeWhatIsThere(from handle: FileHandle) -> Data {
        let descriptor = handle.fileDescriptor
        let flags = fcntl(descriptor, F_GETFL)
        guard flags >= 0, fcntl(descriptor, F_SETFL, flags | O_NONBLOCK) >= 0 else { return Data() }
        var collected = Data()
        var chunk = [UInt8](repeating: 0, count: 64 * 1024)
        while true {
            let count = read(descriptor, &chunk, chunk.count)
            guard count > 0 else { break }
            collected.append(chunk, count: count)
        }
        return collected
    }

    private func hand(_ line: String, from stream: Stream) {
        switch stream {
        case .stdout: onLine?(line)
        case .stderr: onStderrLine?(line)
        }
    }
}
