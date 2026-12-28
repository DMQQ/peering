import Foundation
import RemoteCore

/// Which part of the terminal manager answers a request from the phone, with the request narrowed to what that part can be asked.
///
/// No switch here has a `default`, so a request added to the wire does not compile until it is given an owner.
public enum TerminalRequestRoute: Sendable, Equatable {
    /// The shells themselves: each request checks for itself that the shell is the phone's own.
    case shells(ShellRequest)
    /// Reading and changing the Mac's files, through the id of a running shell or of a browsing scope. One check covers them all: the phone must hold that id.
    case files(scope: UUID, FileRequest)
    /// About the phone or this Mac, with no shell involved.
    case device(DeviceRequest)

    public enum ShellRequest: Sendable, Equatable {
        case list
        case create
        case input(sessionID: UUID, data: Data)
        case resize(sessionID: UUID, columns: UInt16, rows: UInt16)
        case rename(sessionID: UUID, name: String)
        case retitle(sessionID: UUID, command: String)
        case close(sessionID: UUID)
    }

    public enum FileRequest: Sendable, Equatable {
        case search(query: String)
        case list(path: String?)
        case read(path: String)
        case readRange(path: String, offset: Int64)
        case archive(path: String)
        case beginWrite(path: String, totalBytes: Int, md5: String?)
        case writeChunk(path: String, data: Data, isLast: Bool)
        case change(RemoteFileOperation)
    }

    public enum DeviceRequest: Sendable, Equatable {
        case agents
        case startBrowser(id: UUID)
        case registerPushToken(Data)
    }

    public init(_ request: TerminalRequest) {
        switch request {
        case .list: self = .shells(.list)
        case .create: self = .shells(.create)
        case .input(let id, let data): self = .shells(.input(sessionID: id, data: data))
        case .resize(let id, let columns, let rows): self = .shells(.resize(sessionID: id, columns: columns, rows: rows))
        case .rename(let id, let name): self = .shells(.rename(sessionID: id, name: name))
        case .retitle(let id, let command): self = .shells(.retitle(sessionID: id, command: command))
        case .close(let id): self = .shells(.close(sessionID: id))
        case .searchFiles(let id, let query): self = .files(scope: id, .search(query: query))
        case .listDirectory(let id, let path): self = .files(scope: id, .list(path: path))
        case .readFile(let id, let path): self = .files(scope: id, .read(path: path))
        case .readRange(let id, let path, let offset): self = .files(scope: id, .readRange(path: path, offset: offset))
        case .archiveFolder(let id, let path): self = .files(scope: id, .archive(path: path))
        case .beginWrite(let id, let path, let totalBytes, let md5):
            self = .files(scope: id, .beginWrite(path: path, totalBytes: totalBytes, md5: md5))
        case .writeChunk(let id, let path, let data, let isLast):
            self = .files(scope: id, .writeChunk(path: path, data: data, isLast: isLast))
        case .changeFile(let id, let operation): self = .files(scope: id, .change(operation))
        case .agents: self = .device(.agents)
        case .startBrowser(let id): self = .device(.startBrowser(id: id))
        case .registerPushToken(let token): self = .device(.registerPushToken(token))
        }
    }
}
