import Testing

@testable import PeeringKit

@Suite("What a slow folder is probably waiting for")
struct FolderWaitTests {
    private let home = "/Users/me"

    @Test("a folder macOS asks about may be waiting for that question", arguments: [
        "/Users/me/Desktop", "/Users/me/Documents/Work", "/Users/me/Downloads", "/Volumes/Backup/2026",
    ])
    func protectedFolder(path: String) {
        #expect(FolderWait(path: path, home: home, alreadyRead: []) == .mayNeedPermission)
    }

    @Test("a folder macOS never asks about is only slow", arguments: [
        "/Users/me", "/Users/me/Music", "/Users/me/Desktop files", "/Volumes", "/opt",
    ])
    func openFolder(path: String) {
        #expect(FolderWait(path: path, home: home, alreadyRead: []) == .slow)
    }

    @Test("the home folder the Mac has not named yet is only slow")
    func unnamedFolder() {
        #expect(FolderWait(path: nil, home: nil, alreadyRead: []) == .slow)
    }

    @Test("a folder already read this session, or one beside it under the same permission, was allowed")
    func alreadyAllowed() {
        #expect(FolderWait(path: "/Users/me/Desktop", home: home, alreadyRead: ["/Users/me/Desktop"]) == .slow)
        #expect(FolderWait(path: "/Users/me/Desktop/New", home: home, alreadyRead: ["/Users/me/Desktop"]) == .slow)
        #expect(FolderWait(path: "/Users/me/Downloads", home: home, alreadyRead: ["/Users/me/Desktop"]) == .mayNeedPermission)
        #expect(FolderWait(path: "/Volumes/Backup/a", home: home, alreadyRead: ["/Volumes/Backup"]) == .slow)
    }
}
