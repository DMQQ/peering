import Foundation
import Testing
@testable import PeeringKit

struct DiagnosticHeaderTests {
    private let winter = Date(timeIntervalSince1970: 1_798_400_000)

    @Test("the offset is what lines up the export, in UTC, with a Mac log printed in local time")
    func theTimeZoneLineGivesTheOffsetFromUTC() throws {
        let warsaw = try #require(TimeZone(identifier: "Europe/Warsaw"))
        #expect(DiagnosticHeader.timeZoneLine(warsaw, at: winter) == "Time zone: UTC+01:00. The log lines below are in UTC.")
        let newYork = try #require(TimeZone(identifier: "America/New_York"))
        #expect(DiagnosticHeader.timeZoneLine(newYork, at: winter) == "Time zone: UTC-05:00. The log lines below are in UTC.")
    }

    @Test func aZoneOffByHalfAnHourKeepsItsMinutes() throws {
        let kolkata = try #require(TimeZone(identifier: "Asia/Kolkata"))
        #expect(DiagnosticHeader.timeZoneLine(kolkata, at: winter) == "Time zone: UTC+05:30. The log lines below are in UTC.")
    }

    @Test func utcItselfIsPlusZero() throws {
        let utc = try #require(TimeZone(identifier: "UTC"))
        #expect(DiagnosticHeader.timeZoneLine(utc, at: winter) == "Time zone: UTC+00:00. The log lines below are in UTC.")
    }

    @Test func theMacsBuildIsSaidWithWhateverOfItTheHelloCarried() {
        #expect(DiagnosticHeader.macBuild(HostBuild(appVersion: "1.6", appBuild: "202612271", systemVersion: "27.3")) == "Peering 1.6 (202612271), system 27.3")
        #expect(DiagnosticHeader.macBuild(HostBuild(appVersion: nil, appBuild: "202612271", systemVersion: nil)) == "Peering build 202612271")
        #expect(DiagnosticHeader.macBuild(nil) == "not said by the Mac")
    }
}
