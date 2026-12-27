import CoreGraphics
import Foundation
import RemoteCore

enum TerminalRequestWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case list, agents, create, input, resize, rename, retitle, close, startBrowser, listDirectory, readFile, readRange
        case archiveFolder, beginWrite, writeChunk, changeFile, registerPushToken, searchFiles
    }

    static let all: [TerminalRequest] = [
        .list,
        .agents,
        .create,
        .input(sessionID: WireSampleValues.id, data: Data([1, 2])),
        .resize(sessionID: WireSampleValues.id, columns: 80, rows: 24),
        .rename(sessionID: WireSampleValues.id, name: "build"),
        .retitle(sessionID: WireSampleValues.id, command: "make"),
        .close(sessionID: WireSampleValues.id),
        .startBrowser(id: WireSampleValues.id),
        .listDirectory(sessionID: WireSampleValues.id, path: "/tmp"),
        .readFile(sessionID: WireSampleValues.id, path: "/tmp/a.txt"),
        .readRange(sessionID: WireSampleValues.id, path: "/tmp/a.txt", offset: 4096),
        .archiveFolder(sessionID: WireSampleValues.id, path: "/tmp/site"),
        .beginWrite(sessionID: WireSampleValues.id, path: "/tmp/b.txt", totalBytes: 3, md5: "900150983cd24fb0d6963f7d28e17f72"),
        .writeChunk(sessionID: WireSampleValues.id, path: "/tmp/b.txt", data: Data([97, 98, 99]), isLast: true),
        .changeFile(sessionID: WireSampleValues.id, operation: .rename(path: "/tmp/a.txt", to: "/tmp/c.txt")),
        .registerPushToken(Data([0x9B, 0x00])),
        .searchFiles(sessionID: WireSampleValues.id, query: "readme"),
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: TerminalRequest) -> Name {
        switch value {
        case .list: .list
        case .agents: .agents
        case .create: .create
        case .input: .input
        case .resize: .resize
        case .rename: .rename
        case .retitle: .retitle
        case .close: .close
        case .startBrowser: .startBrowser
        case .listDirectory: .listDirectory
        case .readFile: .readFile
        case .readRange: .readRange
        case .archiveFolder: .archiveFolder
        case .beginWrite: .beginWrite
        case .writeChunk: .writeChunk
        case .changeFile: .changeFile
        case .registerPushToken: .registerPushToken
        case .searchFiles: .searchFiles
        }
    }

    static let golden: [Name: String] = [
        .list: #"{"list":{}}"#,
        .agents: #"{"agents":{}}"#,
        .create: #"{"create":{}}"#,
        .input: #"{"input":{"data":"AQI=","sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .resize: #"{"resize":{"columns":80,"rows":24,"sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .rename: #"{"rename":{"name":"build","sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .retitle: #"{"retitle":{"command":"make","sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .close: #"{"close":{"sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .startBrowser: #"{"startBrowser":{"id":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .listDirectory: #"{"listDirectory":{"path":"\/tmp","sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .readFile: #"{"readFile":{"path":"\/tmp\/a.txt","sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .readRange: #"{"readRange":{"offset":4096,"path":"\/tmp\/a.txt","sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .archiveFolder: #"{"archiveFolder":{"path":"\/tmp\/site","sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .beginWrite: #"{"beginWrite":{"md5":"900150983cd24fb0d6963f7d28e17f72","path":"\/tmp\/b.txt","sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F","totalBytes":3}}"#,
        .writeChunk: #"{"writeChunk":{"data":"YWJj","isLast":true,"path":"\/tmp\/b.txt","sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .changeFile: #"{"changeFile":{"operation":{"rename":{"path":"\/tmp\/a.txt","to":"\/tmp\/c.txt"}},"sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .registerPushToken: #"{"registerPushToken":{"_0":"mwA="}}"#,
        .searchFiles: #"{"searchFiles":{"query":"readme","sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
    ]
}

enum TerminalEventWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case fileMatches, snapshot, agents, created, renamed, output, attention, commandFinished, exited, closed, directory
        case fileContents, fileRange, archiveReady, transferFailure, browseFailure, wroteFile, writeFailure
        case fileOperationDone, fileOperationFailure, failed
    }

    static let all: [TerminalEvent] = [
        .fileMatches(sessionID: WireSampleValues.id, query: "readme", matches: [RemoteFileMatch(path: "/tmp/README.md", isDirectory: false)]),
        .snapshot([WireSampleValues.terminal]),
        .agents(installed: ["claude"]),
        .created(WireSampleValues.terminal),
        .renamed(WireSampleValues.terminal),
        .output(sessionID: WireSampleValues.id, data: Data([104, 105])),
        .attention(sessionID: WireSampleValues.id, kind: .password, message: "Password:"),
        .commandFinished(sessionID: WireSampleValues.id, command: "make", duration: 1.5, exitStatus: 0),
        .exited(sessionID: WireSampleValues.id, status: 1),
        .closed(sessionID: WireSampleValues.id),
        .directory(sessionID: WireSampleValues.id, path: "/tmp", entries: [WireSampleValues.entry], truncated: false),
        .fileContents(sessionID: WireSampleValues.id, path: "/tmp/a.txt", kind: .text, offset: 0, totalBytes: 2, data: Data([104, 105]), isLast: true),
        .fileRange(sessionID: WireSampleValues.id, path: "/tmp/a.txt", offset: 0, totalBytes: 2, data: Data([104, 105]), md5: "49f68a5c8493ec2c0bf489821c21fc3b"),
        .archiveReady(sessionID: WireSampleValues.id, folder: "/tmp/site", archivePath: "/tmp/site.zip", totalBytes: 10),
        .transferFailure(sessionID: WireSampleValues.id, path: "/tmp/a.txt", message: "gone"),
        .browseFailure(sessionID: WireSampleValues.id, path: "/root", message: "denied"),
        .wroteFile(sessionID: WireSampleValues.id, path: "/tmp/b.txt", totalBytes: 3),
        .writeFailure(sessionID: WireSampleValues.id, path: "/tmp/b.txt", message: "disk full"),
        .fileOperationDone(sessionID: WireSampleValues.id, path: "/tmp/new", note: "created"),
        .fileOperationFailure(sessionID: WireSampleValues.id, path: "/tmp/new", message: "exists"),
        .failed(sessionID: WireSampleValues.id, message: "no shell"),
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: TerminalEvent) -> Name {
        switch value {
        case .fileMatches: .fileMatches
        case .snapshot: .snapshot
        case .agents: .agents
        case .created: .created
        case .renamed: .renamed
        case .output: .output
        case .attention: .attention
        case .commandFinished: .commandFinished
        case .exited: .exited
        case .closed: .closed
        case .directory: .directory
        case .fileContents: .fileContents
        case .fileRange: .fileRange
        case .archiveReady: .archiveReady
        case .transferFailure: .transferFailure
        case .browseFailure: .browseFailure
        case .wroteFile: .wroteFile
        case .writeFailure: .writeFailure
        case .fileOperationDone: .fileOperationDone
        case .fileOperationFailure: .fileOperationFailure
        case .failed: .failed
        }
    }

    static let golden: [Name: String] = [
        .fileMatches: #"{"fileMatches":{"matches":[{"isDirectory":false,"path":"\/tmp\/README.md"}],"query":"readme","sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .snapshot: #"{"snapshot":{"_0":[{"columns":80,"createdAt":700000000,"id":"00010203-0405-0607-0809-0A0B0C0D0E0F","isRunning":true,"name":"zsh","rows":24}]}}"#,
        .agents: #"{"agents":{"installed":["claude"]}}"#,
        .created: #"{"created":{"_0":{"columns":80,"createdAt":700000000,"id":"00010203-0405-0607-0809-0A0B0C0D0E0F","isRunning":true,"name":"zsh","rows":24}}}"#,
        .renamed: #"{"renamed":{"_0":{"columns":80,"createdAt":700000000,"id":"00010203-0405-0607-0809-0A0B0C0D0E0F","isRunning":true,"name":"zsh","rows":24}}}"#,
        .output: #"{"output":{"data":"aGk=","sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .attention: #"{"attention":{"kind":"password","message":"Password:","sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .commandFinished: #"{"commandFinished":{"command":"make","duration":1.5,"exitStatus":0,"sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .exited: #"{"exited":{"sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F","status":1}}"#,
        .closed: #"{"closed":{"sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .directory: #"{"directory":{"entries":[{"isDirectory":false,"isSymlink":false,"modified":700000000,"name":"a.txt","permissions":"-rw-r--r--","size":2}],"path":"\/tmp","sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F","truncated":false}}"#,
        .fileContents: #"{"fileContents":{"data":"aGk=","isLast":true,"kind":"text","offset":0,"path":"\/tmp\/a.txt","sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F","totalBytes":2}}"#,
        .fileRange: #"{"fileRange":{"data":"aGk=","md5":"49f68a5c8493ec2c0bf489821c21fc3b","offset":0,"path":"\/tmp\/a.txt","sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F","totalBytes":2}}"#,
        .archiveReady: #"{"archiveReady":{"archivePath":"\/tmp\/site.zip","folder":"\/tmp\/site","sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F","totalBytes":10}}"#,
        .transferFailure: #"{"transferFailure":{"message":"gone","path":"\/tmp\/a.txt","sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .browseFailure: #"{"browseFailure":{"message":"denied","path":"\/root","sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .wroteFile: #"{"wroteFile":{"path":"\/tmp\/b.txt","sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F","totalBytes":3}}"#,
        .writeFailure: #"{"writeFailure":{"message":"disk full","path":"\/tmp\/b.txt","sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .fileOperationDone: #"{"fileOperationDone":{"note":"created","path":"\/tmp\/new","sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .fileOperationFailure: #"{"fileOperationFailure":{"message":"exists","path":"\/tmp\/new","sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
        .failed: #"{"failed":{"message":"no shell","sessionID":"00010203-0405-0607-0809-0A0B0C0D0E0F"}}"#,
    ]
}

enum RemoteFileOperationWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case create, rename, delete
    }

    static let all: [RemoteFileOperation] = [
        .create(path: "/tmp/new", kind: .folder),
        .rename(path: "/tmp/a.txt", to: "/tmp/c.txt"),
        .delete(path: "/tmp/c.txt"),
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: RemoteFileOperation) -> Name {
        switch value {
        case .create: .create
        case .rename: .rename
        case .delete: .delete
        }
    }

    static let golden: [Name: String] = [
        .create: #"{"create":{"kind":"folder","path":"\/tmp\/new"}}"#,
        .rename: #"{"rename":{"path":"\/tmp\/a.txt","to":"\/tmp\/c.txt"}}"#,
        .delete: #"{"delete":{"path":"\/tmp\/c.txt"}}"#,
    ]
}
