import RemoteCore

/// A create, rename or delete the Mac has not answered yet.
public struct RemoteFileChange: Equatable, Sendable {
    /// Held rather than only the path: the answer says what happened but not what was asked, and a rename's path is built from both.
    public let operation: RemoteFileOperation
    /// The file's own path for a rename, not the one it becomes: the Mac's answer echoes what it was sent, and is matched on this.
    public let path: String

    public init(operation: RemoteFileOperation, path: String) {
        self.operation = operation
        self.path = path
    }
}
