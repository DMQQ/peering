import Foundation
import Testing

@testable import RemoteCore

struct HostSettingsTests {
    @Test func commandSurvivesTheWire() throws {
        let patch = HostSettings(captureFrameRate: 30, screenScale: 2, keepMacAwake: true)
        let data = try MessageCodec.encode(RemoteCommand.setHostSettings(patch))
        let decoded = try MessageCodec.decode(RemoteCommand.self, from: data)
        #expect(decoded == .setHostSettings(patch))
    }

    @Test func untouchedFieldsStayNilSoAPatchChangesOnlyWhatItNames() throws {
        let data = try MessageCodec.encode(HostSettings(keepRunningWithLidClosed: true))
        let decoded = try MessageCodec.decode(HostSettings.self, from: data)
        #expect(decoded.keepRunningWithLidClosed == true)
        #expect(decoded.captureFrameRate == nil)
        #expect(decoded.keepMacAwake == nil)
    }

    @Test func sleepIsAnActionAPatchCarriesAndNeverStateToKeep() throws {
        let data = try MessageCodec.encode(HostSettings(sleepNow: true))
        #expect(try MessageCodec.decode(HostSettings.self, from: data).sleepNow == true)
        #expect(HostSettings(captureFrameRate: 30).applying(HostSettings(sleepNow: true)).sleepNow == nil)
        #expect(!HostSettings(sleepNow: true).carriesStreamPreferences)
    }

    @Test func onlyStreamFieldsMakeThePatchThePhonesOwn() {
        #expect(HostSettings(captureResolution: "half").carriesStreamPreferences)
        #expect(!HostSettings(captureCodec: "h264").carriesStreamPreferences)
        #expect(HostSettings(screenScale: 0).carriesStreamPreferences)
        #expect(!HostSettings(keepAwakeOnBattery: true, keepRunningWithLidClosed: true).carriesStreamPreferences)
    }

    @Test func helloFromBeforeThisFeatureReadsAsNoSupport() throws {
        let oldClient = #"{"clientID":"a","clientName":"b","protocolVersion":21,"wantsPairing":false}"#
        let client = try MessageCodec.decode(ClientHello.self, from: Data(oldClient.utf8))
        #expect(client.readsHostSettings == nil)

        let oldHost = #"{"serverID":"a","hostName":"b","protocolVersion":21,"alreadyPaired":true}"#
        let host = try MessageCodec.decode(ServerHello.self, from: Data(oldHost.utf8))
        #expect(host.acceptsHostSettings == nil)
    }

    @Test func settingsTravelOnTheInteractiveStream() {
        #expect(StreamRouting.stream(for: Frame(kind: .hostSettings)) == .interactive)
    }

    @Test func appliedPatchChangesOnlyItsFieldsAndLeavesTheLidAndStateAlone() {
        let state = HostSettings(
            captureResolution: "full", captureFrameRate: 60, keepMacAwake: false,
            wakeScheduleHour: 7, keepRunningWithLidClosed: false, lidCloseRuleInstalled: true
        )
        let shown = state.applying(HostSettings(captureFrameRate: 30, keepMacAwake: true, keepRunningWithLidClosed: true))
        #expect(shown.captureFrameRate == 30)
        #expect(shown.keepMacAwake == true)
        #expect(shown.captureResolution == "full")
        #expect(shown.wakeScheduleHour == 7)
        #expect(shown.keepRunningWithLidClosed == false)
        #expect(shown.lidCloseRuleInstalled == true)
    }
}
