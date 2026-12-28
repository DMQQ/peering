import Foundation
import Testing

@testable import PeeringKit

@Suite("Which folders a browser has asked for, which failed, and where it is")
struct RemoteBrowseLedgerTests {
    private let shell = UUID()
    private let other = UUID()

    private func key(_ path: String?, _ id: UUID? = nil) -> RemoteDirectoryKey {
        RemoteDirectoryKey(terminalID: id ?? shell, path: path)
    }

    @Test("a listing settles the ask for its folder and clears what that folder last failed with")
    func aListingSettlesItsFolder() {
        var ledger = RemoteBrowseLedger(pending: [key("/work")], failures: [key("/work"): "denied"], paths: [shell: "/"])

        ledger.listed("/work", through: shell)

        #expect(ledger.pending.isEmpty)
        #expect(ledger.failures.isEmpty)
        #expect(ledger.paths == [shell: "/"])
    }

    @Test("the first listing of a browser names the folder it is on and settles the ask that named none")
    func theFirstListingNamesTheHomeFolder() {
        var ledger = RemoteBrowseLedger(pending: [key(nil)], failures: [key(nil): "timed out"])

        ledger.listed("/Users/me", through: shell)

        #expect(ledger.paths == [shell: "/Users/me"])
        #expect(ledger.pending.isEmpty)
        #expect(ledger.failures.isEmpty)
    }

    @Test("a listing does not move a browser that is already on a folder")
    func aLaterListingDoesNotMoveTheBrowser() {
        var ledger = RemoteBrowseLedger(pending: [key("/work/app")], paths: [shell: "/work"])

        ledger.listed("/work/app", through: shell)

        #expect(ledger.paths == [shell: "/work"])
    }

    @Test("a folder that fails to open is no longer waited for, and says why")
    func aFailedFolderSaysWhy() {
        var ledger = RemoteBrowseLedger(pending: [key("/secret")], paths: [shell: "/"])

        ledger.failed("/secret", through: shell, saying: "Permission denied")

        #expect(ledger.pending.isEmpty)
        #expect(ledger.failures == [key("/secret"): "Permission denied"])
    }

    @Test("a failure while the ask that named no folder is outstanding is that ask's answer too")
    func aFailureAnswersTheAskThatNamedNoFolder() {
        var ledger = RemoteBrowseLedger(pending: [key(nil)])

        ledger.failed("/Users/me", through: shell, saying: "Not reachable")

        #expect(ledger.pending.isEmpty)
        #expect(ledger.failures == [key("/Users/me"): "Not reachable", key(nil): "Not reachable"])
        #expect(ledger.paths.isEmpty)
    }

    @Test("a folder that fails later does not land on the home listing's entry")
    func aLaterFailureLeavesTheHomeEntryAlone() {
        var ledger = RemoteBrowseLedger(pending: [key("/secret")], paths: [shell: "/Users/me"])

        ledger.failed("/secret", through: shell, saying: "Permission denied")

        #expect(ledger.failures[key(nil)] == nil)
    }

    @Test("another shell's asks, failures and folder are left as they were")
    func anotherShellIsUntouched() {
        var ledger = RemoteBrowseLedger(
            pending: [key("/work"), key("/work", other), key(nil, other)],
            failures: [key("/tmp", other): "denied"],
            paths: [other: "/srv"]
        )

        ledger.listed("/work", through: shell)
        ledger.failed("/tmp", through: shell, saying: "gone")

        #expect(ledger.pending == [key("/work", other), key(nil, other)])
        #expect(ledger.failures == [key("/tmp", other): "denied", key("/tmp"): "gone"])
        #expect(ledger.paths == [other: "/srv", shell: "/work"])
    }
}
