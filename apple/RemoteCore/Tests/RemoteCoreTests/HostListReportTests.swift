import Foundation
import Network
import Testing

@testable import RemoteCore

@Suite("What listeners are told of the Macs found, across a browser being replaced")
struct HostListReportTests {
    private static func host(_ id: String, name: String? = nil) -> DiscoveredHost {
        DiscoveredHost(
            id: id, name: name ?? id, endpoint: .hostPort(host: "127.0.0.1", port: 5900), protocolVersion: ProtocolInfo.version,
            interfaceCount: 1
        )
    }

    private static let studio = host("studio")
    private static let laptop = host("laptop")

    @Test("a change in what the browser finds is told, and the same list again is not")
    func tellsChangesOnce() {
        var report = HostListReport()
        let answer1 = report.found([Self.studio])
        #expect(answer1 == [Self.studio])
        let answer2 = report.found([Self.studio])
        #expect(answer2 == nil)
        let answer3 = report.found([])
        #expect(answer3 == [])
    }

    @Test("a restart that finds nothing is told as an empty list once the grace is over")
    func aRestartThatFindsNothingEmptiesTheList() throws {
        var report = HostListReport()
        _ = report.found([Self.studio])
        let answer4 = report.browserWentAway()
        let restart = try #require(answer4)
        #expect(report.told == [Self.studio])
        let answer5 = report.graceEnded(restart)
        #expect(answer5 == [])
        #expect(report.told.isEmpty)
    }

    @Test("a restart that finds the same Mac again never tells an empty list, and tells the list afresh")
    func aRestartThatFindsTheMacAgainDoesNotFlash() throws {
        var report = HostListReport()
        _ = report.found([Self.studio])
        let answer6 = report.browserWentAway()
        let restart = try #require(answer6)
        let answer7 = report.found([])
        #expect(answer7 == nil)
        let answer8 = report.found([Self.studio])
        #expect(answer8 == [Self.studio])
        let answer9 = report.graceEnded(restart)
        #expect(answer9 == nil)
    }

    @Test("Macs found one by one after a restart are held until all those told before are back")
    func aPartialListIsHeld() throws {
        var report = HostListReport()
        _ = report.found([Self.laptop, Self.studio])
        let answer10 = report.browserWentAway()
        _ = try #require(answer10)
        let answer11 = report.found([Self.laptop])
        #expect(answer11 == nil)
        #expect(report.told == [Self.laptop, Self.studio])
        let answer12 = report.found([Self.laptop, Self.studio])
        #expect(answer12 == [Self.laptop, Self.studio])
    }

    @Test("a Mac that did not come back is dropped when the grace is over, and the rest are kept")
    func aMacThatStayedAwayIsDroppedAtTheEnd() throws {
        var report = HostListReport()
        _ = report.found([Self.laptop, Self.studio])
        let answer13 = report.browserWentAway()
        let restart = try #require(answer13)
        _ = report.found([Self.laptop])
        let answer14 = report.graceEnded(restart)
        #expect(answer14 == [Self.laptop])
    }

    @Test("a Mac that came back renamed counts as back")
    func aRenamedMacCountsAsBack() throws {
        var report = HostListReport()
        _ = report.found([Self.studio])
        let answer15 = report.browserWentAway()
        _ = try #require(answer15)
        let renamed = Self.host("studio", name: "Studio 2")
        let answer16 = report.found([renamed])
        #expect(answer16 == [renamed])
    }

    @Test("nothing is waited for when no Mac had been told, or while a wait is already running")
    func noWaitWithoutAListOrDuringOne() throws {
        var report = HostListReport()
        let answer17 = report.browserWentAway()
        #expect(answer17 == nil)
        _ = report.found([Self.studio])
        let answer18 = report.browserWentAway()
        _ = try #require(answer18)
        let answer19 = report.browserWentAway()
        #expect(answer19 == nil)
    }

    @Test("the wait of an earlier restart does not end a later one early")
    func anEarlierWaitEndsNothing() throws {
        var report = HostListReport()
        _ = report.found([Self.studio])
        let answer20 = report.browserWentAway()
        let first = try #require(answer20)
        _ = report.found([Self.studio])
        let answer21 = report.browserWentAway()
        let second = try #require(answer21)
        let answer22 = report.graceEnded(first)
        #expect(answer22 == nil)
        #expect(report.told == [Self.studio])
        let answer23 = report.graceEnded(second)
        #expect(answer23 == [])
    }

    @Test("after the grace the browser's changes are told as they come")
    func afterTheGraceChangesAreTold() throws {
        var report = HostListReport()
        _ = report.found([Self.studio])
        let answer24 = report.browserWentAway()
        let restart = try #require(answer24)
        _ = report.graceEnded(restart)
        let answer25 = report.found([Self.studio])
        #expect(answer25 == [Self.studio])
        let answer26 = report.found([Self.studio])
        #expect(answer26 == nil)
    }
}
