/// A file on its way to the Mac through one shell.
public struct RemoteFileWrite: Equatable, Sendable {
    /// A save reads the file back so the editor shows what is on disk; an upload asks for the folder again so the file appears. Otherwise the same operation, hence one record.
    public enum Door: Sendable {
        case save
        case upload
    }

    public let door: Door
    /// What the Mac's answer is matched on, since it names the file it wrote.
    public let path: String

    public init(door: Door, path: String) {
        self.door = door
        self.path = path
    }
}
