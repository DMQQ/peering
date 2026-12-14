import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("The Mac's build on analytics events")
struct HostBuildTests {
    @Test func aHelloWithAVersionBecomesTheThreeEventProperties() {
        let hello = ServerHello(
            serverID: "s", hostName: "Mac", protocolVersion: ProtocolInfo.version, alreadyPaired: true,
            hostAppVersion: "1.4.2", hostAppBuild: "87", hostSystemVersion: "15.2.1"
        )
        let properties = HostBuild(hello: hello)?.analyticsProperties
        #expect(properties == ["mac_app_version": "1.4.2", "mac_app_build": "87", "mac_os_version": "15.2.1"])
    }

    @Test func aHelloFromAMacThatSentNothingIsNoBuildAtAll() {
        let hello = ServerHello(serverID: "s", hostName: "Mac", protocolVersion: ProtocolInfo.version, alreadyPaired: true)
        #expect(HostBuild(hello: hello) == nil)
    }

    @Test func aHelloWithOnlyTheBuildCarriesOnlyThat() {
        let hello = ServerHello(
            serverID: "s", hostName: "Mac", protocolVersion: ProtocolInfo.version, alreadyPaired: true, hostAppBuild: "87"
        )
        #expect(HostBuild(hello: hello)?.analyticsProperties == ["mac_app_build": "87"])
    }

    @Test func aBlankVersionIsTreatedAsAbsent() {
        let hello = ServerHello(
            serverID: "s", hostName: "Mac", protocolVersion: ProtocolInfo.version, alreadyPaired: true, hostAppVersion: ""
        )
        #expect(HostBuild(hello: hello) == nil)
    }

    @Test func thisAppReadsItsBundleAndTheOperatingSystem() {
        let build = HostBuild.ofThisApp(
            info: ["CFBundleShortVersionString": "1.4.2", "CFBundleVersion": "87"],
            system: OperatingSystemVersion(majorVersion: 15, minorVersion: 2, patchVersion: 1)
        )
        #expect(build.appVersion == "1.4.2")
        #expect(build.appBuild == "87")
        #expect(build.systemVersion == "15.2.1")
    }

    @Test func aBundleWithoutVersionKeysLeavesThemAbsent() {
        let build = HostBuild.ofThisApp(info: nil, system: OperatingSystemVersion(majorVersion: 15, minorVersion: 0, patchVersion: 0))
        #expect(build.appVersion == nil)
        #expect(build.appBuild == nil)
        #expect(build.systemVersion == "15.0.0")
    }

    @Test func aSessionEventCarriesItsOwnMacsBuildWhateverIsActiveNow() {
        let own = HostBuild(appVersion: "1.4.2", appBuild: "87", systemVersion: nil)
        let context = ConnectionTelemetry.Context(
            routes: "lan", network: NetworkContext(interface: "wifi", isExpensive: false, isConstrained: false, pathChanges: 0),
            networkChangesDuringSession: 0, hostPlatform: "macos", quotaBucket: nil, hostBuild: own
        )
        let properties = ConnectionTelemetry.properties(for: context, diagnosis: nil)
        #expect(properties["mac_app_version"] as? String == "1.4.2")
        #expect(properties["mac_app_build"] as? String == "87")
        #expect(properties["mac_os_version"] == nil)
    }

    @Test func aSessionEventForAMacWithNoBuildCarriesNoneOfTheProperties() {
        let context = ConnectionTelemetry.Context(
            routes: "lan", network: NetworkContext(interface: "wifi", isExpensive: false, isConstrained: false, pathChanges: 0),
            networkChangesDuringSession: 0, hostPlatform: "macos", quotaBucket: nil
        )
        let properties = ConnectionTelemetry.properties(for: context, diagnosis: nil)
        #expect(properties.keys.allSatisfy { !$0.hasPrefix("mac_") })
    }

    @Test func eventsCarryTheActiveMacOnlyWhileItsSessionIsOpen() {
        let build = HostBuild(appVersion: "1.4.2", appBuild: nil, systemVersion: nil)
        #expect(HostBuild.carriedByEvents(ofActiveSession: build, isOpen: true) == build)
        #expect(HostBuild.carriedByEvents(ofActiveSession: build, isOpen: false) == nil)
        #expect(HostBuild.carriedByEvents(ofActiveSession: nil, isOpen: true) == nil)
    }
}
