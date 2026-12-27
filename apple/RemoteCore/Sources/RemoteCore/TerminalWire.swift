import Foundation

public struct TerminalSessionInfo: Codable, Equatable, Sendable, Identifiable {
    public let id: UUID
    public let name: String
    public let isRunning: Bool

    /// Optional so a Mac too old to send it reads as unknown. Without the grid a client lays history out at 80x24 and full-screen frames wrap beyond reflow.
    public let columns: Int?
    public let rows: Int?
    public let createdAt: Date?

    public init(
        id: UUID,
        name: String,
        isRunning: Bool,
        columns: Int? = nil,
        rows: Int? = nil,
        createdAt: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.isRunning = isRunning
        self.columns = columns
        self.rows = rows
        self.createdAt = createdAt
    }
}

/// No path: it is the listing's path plus this name.
public struct RemoteDirectoryEntry: Codable, Equatable, Sendable {
    public let name: String
    /// True for a symbolic link to a folder too; ``isSymlink`` tells the two apart.
    public let isDirectory: Bool
    public let isSymlink: Bool
    public let size: Int64
    public let permissions: String
    public let modified: Date?

    public init(
        name: String,
        isDirectory: Bool,
        isSymlink: Bool,
        size: Int64,
        permissions: String,
        modified: Date?
    ) {
        self.name = name
        self.isDirectory = isDirectory
        self.isSymlink = isSymlink
        self.size = size
        self.permissions = permissions
        self.modified = modified
    }
}

extension RemoteDirectoryEntry {
    /// Only a regular file counts: a symbolic link's own mode carries the execute bit whether or not
    /// the thing it points at does, so a link would be a run button that fails.
    public var isExecutable: Bool {
        let bits = Array(permissions)
        // Type, then owner, group and others; execute is at 3, 6 and 9.
        guard bits.count == 10, bits[0] == "-" else { return false }
        // `s` and `t` (setuid, setgid, sticky) appear only where the execute bit is set too.
        func isExecuteMark(_ character: Character) -> Bool {
            character == "x" || character == "s" || character == "t"
        }
        return isExecuteMark(bits[3]) || isExecuteMark(bits[6]) || isExecuteMark(bits[9])
    }
}

/// Two cases and not ``RemoteFileKind``: that type answers "what are these bytes and how should
/// they be drawn", which is a question about a preview and has no answer for a folder.
public enum RemoteEntryKind: String, Codable, Equatable, Sendable, WireEnum {
    case file
    case folder
}

public enum RemoteFileOperation: Codable, Equatable, Sendable {
    case create(path: String, kind: RemoteEntryKind)
    /// A name, not a path: a rename that took a path could cross folders, which is a different
    /// feature. The two ends both hold ``RemoteFileName/isValid(_:)``, which refuses a slash.
    case rename(path: String, to: String)
    /// Recursive, and the recursion is the caller's decision: what arrives here has already been
    /// through a confirmation, and the host cannot ask again with nobody at its screen.
    case delete(path: String)
}

public enum TerminalRequest: Codable, Equatable, Sendable {
    case list
    /// Which coding-agent commands this Mac has installed. Answered with ``TerminalEvent/agents(installed:)``.
    case agents
    case create
    case input(sessionID: UUID, data: Data)
    case resize(sessionID: UUID, columns: UInt16, rows: UInt16)
    case rename(sessionID: UUID, name: String)
    /// A name the terminal earns by being used: the last command sent to it. The host ignores
    /// this once the terminal has been named by hand.
    case retitle(sessionID: UUID, command: String)
    case close(sessionID: UUID)
    case startBrowser(id: UUID)
    /// One folder's contents, for the file browser. `nil` means the Mac's home folder, the one path
    /// the phone cannot work out for itself; the answer carries the path it resolved to.
    case listDirectory(sessionID: UUID, path: String?)    /// A file's contents, for the browser's preview. Read-only, and bounded: see
    /// ``TerminalEvent/fileContents(sessionID:path:offset:totalBytes:data:isLast:)``.
    case readFile(sessionID: UUID, path: String)
    /// One piece of a file for a download, from `offset`. Any size up to ``FileDownloadLimits/maximumBytes``; the answer is ``TerminalEvent/fileRange(sessionID:path:offset:totalBytes:data:)``.
    case readRange(sessionID: UUID, path: String, offset: Int64)
    /// Zips a folder on the Mac so it can be downloaded as one file; answered by ``TerminalEvent/archiveReady(sessionID:folder:archivePath:totalBytes:)``.
    case archiveFolder(sessionID: UUID, path: String)
    /// The size is declared up front so a Mac can refuse cheaply; the file is replaced only once
    /// ``writeChunk(sessionID:path:data:isLast:)`` says the last piece arrived. `md5` is lowercase
    /// hex of the whole file; omitting it skips verification.
    case beginWrite(sessionID: UUID, path: String, totalBytes: Int, md5: String? = nil)
    case writeChunk(sessionID: UUID, path: String, data: Data, isLast: Bool)
    case changeFile(sessionID: UUID, operation: RemoteFileOperation)
    /// The phone's APNs token, sent at ready and on change, so the host can wake an unreachable phone when a terminal needs attention.
    case registerPushToken(Data)
    /// Files and folders under the home folder by name, from the Mac's index. Sent only to a host that set ``ServerHello/searchesFiles``: an older one cannot decode it.
    case searchFiles(sessionID: UUID, query: String)
}

public struct RemoteFileMatch: Codable, Equatable, Sendable, Identifiable {
    public let path: String
    public let isDirectory: Bool
    public var id: String { path }

    public init(path: String, isDirectory: Bool) {
        self.path = path
        self.isDirectory = isDirectory
    }
}

public enum TerminalAttentionKind: String, Codable, Equatable, Sendable, WireEnum {
    case confirmation
    case password
}

/// Terminal state and byte output sent by the host. Output remains bytes because a PTY may
/// split UTF-8 scalars between reads and emits ANSI control sequences by design.
public enum TerminalEvent: Codable, Equatable, Sendable {
    /// The answer to ``TerminalRequest/searchFiles(sessionID:query:)``; `query` says which keystroke it answers.
    case fileMatches(sessionID: UUID, query: String, matches: [RemoteFileMatch])
    case snapshot([TerminalSessionInfo])
    case agents(installed: [String])
    case created(TerminalSessionInfo)
    case renamed(TerminalSessionInfo)
    case output(sessionID: UUID, data: Data)
    case attention(sessionID: UUID, kind: TerminalAttentionKind, message: String)
    case commandFinished(sessionID: UUID, command: String?, duration: TimeInterval, exitStatus: Int32)
    case exited(sessionID: UUID, status: Int32)
    case closed(sessionID: UUID)
    /// One folder's contents, sorted by the host (folders first, then names) so every client shows
    /// the same order without agreeing on how to compare strings. `truncated` says the host's entry
    /// cap was reached and there is more on disk than was sent.
    case directory(sessionID: UUID, path: String, entries: [RemoteDirectoryEntry], truncated: Bool)
    /// Chunked because a large frame on the control channel queues every keystroke behind it.
    /// `totalBytes` is the size on disk, so offset plus length says a file was cut short.
    /// `kind` rides on every piece, since the client cannot preview until it knows text from picture.
    case fileContents(
        sessionID: UUID,
        path: String,
        kind: RemoteFileKind,
        offset: Int,
        totalBytes: Int,
        data: Data,
        isLast: Bool
    )
    /// One piece of a download. `totalBytes` is the file's size, so the client knows how many more to ask for; pieces may arrive out of order, which is why each names its offset.
    /// `md5` is the whole file's checksum, carried by the piece at offset 0 only (the pieces may arrive in any order, and hashing the file once is enough).
    case fileRange(sessionID: UUID, path: String, offset: Int64, totalBytes: Int64, data: Data, md5: String? = nil)
    /// The folder is zipped at `archivePath`, ready to be read with ``TerminalRequest/readRange(sessionID:path:offset:)``. The Mac deletes it once the last piece has been read.
    case archiveReady(sessionID: UUID, folder: String, archivePath: String, totalBytes: Int64)
    /// A download or a zip that could not be made. `path` is the one the client asked about.
    case transferFailure(sessionID: UUID, path: String, message: String)
    /// Not ``failed``, which lands on the terminal's tab instead.
    case browseFailure(sessionID: UUID, path: String, message: String)
    case wroteFile(sessionID: UUID, path: String, totalBytes: Int)
    /// Not ``browseFailure``, which is a file that could not be read and clears the panel; the right
    /// answer to a failed save is to leave the editor open on the text the user still has.
    case writeFailure(sessionID: UUID, path: String, message: String)
    /// `path` echoes what the client sent (the old path for a rename), since a client cannot recognise an answer spelled differently.
    case fileOperationDone(sessionID: UUID, path: String, note: String)
    case fileOperationFailure(sessionID: UUID, path: String, message: String)
    case failed(sessionID: UUID?, message: String)
}

extension RemoteFileOperation: WireUnion {
    public static func hasWireCase(named name: String) -> Bool { CodingKeys(stringValue: name) != nil }
}

extension TerminalRequest: WireUnion {
    public static func hasWireCase(named name: String) -> Bool { CodingKeys(stringValue: name) != nil }
}

extension TerminalEvent: WireUnion {
    public static func hasWireCase(named name: String) -> Bool { CodingKeys(stringValue: name) != nil }
}
