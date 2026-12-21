import Foundation
import Testing

@testable import RemoteCore

struct HostCleanupTests {
    @Test func sleepIsPutBackBeforeTheRuleThatChangesItIsRemoved() throws {
        let script = HostCleanup.sleepUndoScript(cancellingDailyWake: false)
        let setting = try #require(script.range(of: "disablesleep 0"))
        let rule = try #require(script.range(of: "rm -f"))
        #expect(setting.lowerBound < rule.lowerBound)
        #expect(!script.contains("repeat cancel"))
    }

    @Test func theDailyWakeIsCancelledLastAndOnlyOnRequest() throws {
        let script = HostCleanup.sleepUndoScript(cancellingDailyWake: true)
        let rule = try #require(script.range(of: "rm -f"))
        let wake = try #require(script.range(of: "repeat cancel"))
        #expect(rule.lowerBound < wake.lowerBound)
    }

    @Test func permissionsAreResetForTheAppsOwnBundleOnly() {
        #expect(HostCleanup.permissionResetArguments(bundleID: "pl.dmq.peering.host") == ["reset", "All", "pl.dmq.peering.host"])
    }

    @Test func leftoversStayInsideTheGivenLibraryAndNameTheBundle() {
        let library = URL(fileURLWithPath: "/Users/someone/Library")
        let paths = HostCleanup.leftovers(bundleID: "pl.dmq.peering.host", library: library).map(\.path)
        #expect(paths.count == 5)
        #expect(paths.allSatisfy { $0.hasPrefix("/Users/someone/Library/") && $0.contains("pl.dmq.peering.host") })
        #expect(paths.contains("/Users/someone/Library/Preferences/pl.dmq.peering.host.plist"))
    }

    @Test func theAfterQuitScriptQuotesPathsWithSpacesAndWaitsFirst() throws {
        let library = URL(fileURLWithPath: "/Users/some one/Library")
        let leftovers = HostCleanup.leftovers(bundleID: "pl.dmq.peering.host", library: library)
        let script = HostCleanup.afterQuitScript(bundleID: "pl.dmq.peering.host", leftovers: leftovers)
        #expect(script.hasPrefix("/bin/sleep 2"))
        #expect(script.contains("'/Users/some one/Library/Preferences/pl.dmq.peering.host.plist'"))
    }
}
