import Foundation
import Testing
import os

@testable import PeeringKit

@Suite("The Mac host's preferences keep their keys, their stored form, and a value they cannot read")
struct HostDefaultsTests {
    private let temporary = TemporaryDefaults()

    /// Stands for the host's own codec enum, which this package does not see.
    private enum Codec: String, HostPreferenceValue {
        case h264, hevc
    }

    private final class Reports: Sendable {
        private let seen = OSAllocatedUnfairLock(initialState: [UnreadableStoredValue]())
        var all: [UnreadableStoredValue] { seen.withLock { $0 } }
        func add(_ unreadable: UnreadableStoredValue) { seen.withLock { $0.append(unreadable) } }
    }

    private func host(over suite: UserDefaults, reports: Reports = Reports()) -> HostDefaults {
        HostDefaults(suite: suite) { reports.add($0) }
    }

    @Test func nothingStoredGivesEachSettingItsDefault() {
        let defaults = host(over: temporary.make())

        #expect(defaults.captureCodec(default: Codec.hevc).value == .hevc)
        #expect(defaults.keepAwakeScheduleStartHour.value == 7)
        #expect(defaults.keepAwakeScheduleEndHour.value == 23)
        #expect(defaults.analyticsEnabled.value)
        #expect(!defaults.preventLidCloseSleep.value)
        #expect(defaults.wakeScheduleHour.value == nil)
        #expect(defaults.clientNames.value.isEmpty)
        #expect(defaults.updateRemindedAt.value == .distantPast)
    }

    @Test func whatAnInstalledHostStoredIsReadUnderTheSameKeys() {
        let suite = temporary.make()
        let reminded = Date(timeIntervalSince1970: 1_700_000_000)
        suite.set("h264", forKey: "captureCodec")
        suite.set(["A1": "Kitchen phone"], forKey: "Peering.clientNames")
        suite.set(6, forKey: "wakeScheduleHour")
        suite.set(true, forKey: "keepRunningWithLidClosed")
        suite.set(true, forKey: "preventLidCloseSleep")
        suite.set(true, forKey: "keepAwakeOnBattery")
        suite.set(true, forKey: "keepAwakeScheduleEnabled")
        suite.set(9, forKey: "keepAwakeScheduleStartHour")
        suite.set(18, forKey: "keepAwakeScheduleEndHour")
        suite.set(["/tmp/a"], forKey: "pl.dmq.peering.host.uploadFolders")
        suite.set(true, forKey: "largerTextWhileStreaming")
        suite.set(["display": 1, "original": 2, "enlarged": 3], forKey: "largerTextPendingRestore")
        suite.set("2.4", forKey: "updateRemindedVersion")
        suite.set(reminded, forKey: "updateRemindedAt")
        suite.set(["A1"], forKey: "Peering.agentDecisionsOnlyClients")
        suite.set(false, forKey: "Peering.analyticsEnabled")
        suite.set(Data("[]".utf8), forKey: "Peering.sessions")
        suite.set(Data("{}".utf8), forKey: "Peering.openSessions")
        let defaults = host(over: suite)

        #expect(defaults.captureCodec(default: Codec.hevc).value == .h264)
        #expect(defaults.clientNames.value == ["A1": "Kitchen phone"])
        #expect(defaults.wakeScheduleHour.value == 6)
        #expect(defaults.keepRunningWithLidClosed.value)
        #expect(defaults.preventLidCloseSleep.value)
        #expect(defaults.keepAwakeOnBattery.value)
        #expect(defaults.keepAwakeScheduleEnabled.value)
        #expect(defaults.keepAwakeScheduleStartHour.value == 9)
        #expect(defaults.keepAwakeScheduleEndHour.value == 18)
        #expect(defaults.uploadFolders.value == ["/tmp/a"])
        #expect(defaults.largerTextWhileStreaming.value)
        #expect(defaults.largerTextPendingRestore.value == ["display": 1, "original": 2, "enlarged": 3])
        #expect(defaults.updateRemindedVersion.value == "2.4")
        #expect(defaults.updateRemindedAt.value == reminded)
        #expect(defaults.agentDecisionsOnlyClients.value == ["A1"])
        #expect(!defaults.analyticsEnabled.value)
        #expect(defaults.sessions.value == Data("[]".utf8))
        #expect(defaults.openSessions.value == Data("{}".utf8))
    }

    @Test func aWriteIsStoredInTheFormOlderBuildsRead() {
        let suite = temporary.make()
        let defaults = host(over: suite)
        let reminded = Date(timeIntervalSince1970: 1_700_000_000)

        defaults.captureCodec(default: Codec.hevc).set(.h264)
        defaults.keepAwakeOnBattery.set(true)
        defaults.keepAwakeScheduleStartHour.set(5)
        defaults.clientNames.set(["A1": "Kitchen phone"])
        defaults.uploadFolders.set(["/tmp/a", "/tmp/b"])
        defaults.updateRemindedAt.set(reminded)

        #expect(suite.string(forKey: "captureCodec") == "h264")
        #expect(suite.object(forKey: "keepAwakeOnBattery") as? Bool == true)
        #expect(suite.object(forKey: "keepAwakeScheduleStartHour") as? Int == 5)
        #expect(suite.dictionary(forKey: "Peering.clientNames") as? [String: String] == ["A1": "Kitchen phone"])
        #expect(suite.stringArray(forKey: "pl.dmq.peering.host.uploadFolders") == ["/tmp/a", "/tmp/b"])
        #expect(suite.object(forKey: "updateRemindedAt") as? Date == reminded)
        #expect(host(over: suite).captureCodec(default: Codec.hevc).value == .h264)
    }

    @Test func aSettingWithNoDefaultIsRemovedByNothing() {
        let suite = temporary.make()
        let defaults = host(over: suite)

        defaults.wakeScheduleHour.set(6)
        #expect(suite.object(forKey: "wakeScheduleHour") as? Int == 6)

        defaults.wakeScheduleHour.set(nil)
        #expect(suite.object(forKey: "wakeScheduleHour") == nil)
        #expect(defaults.wakeScheduleHour.value == nil)
    }

    @Test func removingASettingLeavesItsDefault() {
        let suite = temporary.make()
        let defaults = host(over: suite)
        defaults.clientNames.set(["A1": "Kitchen phone"])

        defaults.clientNames.remove()

        #expect(suite.object(forKey: "Peering.clientNames") == nil)
        #expect(defaults.clientNames.value.isEmpty)
    }

    @Test func aValueThatCannotBeReadGivesTheDefaultAndStaysWhereItIs() {
        let suite = temporary.make()
        suite.set(["nine"], forKey: "keepAwakeScheduleStartHour")
        let defaults = host(over: suite)

        #expect(defaults.keepAwakeScheduleStartHour.value == 7)
        #expect(suite.stringArray(forKey: "keepAwakeScheduleStartHour") == ["nine"])
    }

    @Test func aCodecThisBuildDoesNotKnowIsKeptAndTheDefaultUsed() {
        let suite = temporary.make()
        suite.set("av1", forKey: "captureCodec")
        let reports = Reports()
        let defaults = host(over: suite, reports: reports)

        #expect(defaults.captureCodec(default: Codec.hevc).value == .hevc)
        #expect(suite.string(forKey: "captureCodec") == "av1")
        #expect(reports.all == [UnreadableStoredValue(key: "captureCodec", byteCount: 0, reason: .typeMismatch)])
    }

    @Test func aValueThatCannotBeReadIsReportedOnceHoweverOftenItIsRead() {
        let suite = temporary.make()
        suite.set(["nine"], forKey: "keepAwakeScheduleStartHour")
        suite.set("late", forKey: "keepAwakeScheduleEndHour")
        let reports = Reports()
        let defaults = host(over: suite, reports: reports)

        for _ in 0..<3 {
            _ = defaults.keepAwakeScheduleStartHour.value
            _ = defaults.keepAwakeScheduleEndHour.value
            _ = defaults.keepAwakeOnBattery.value
        }

        #expect(reports.all == [
            UnreadableStoredValue(key: "keepAwakeScheduleStartHour", byteCount: 0, reason: .typeMismatch),
            UnreadableStoredValue(key: "keepAwakeScheduleEndHour", byteCount: 0, reason: .typeMismatch),
        ])
    }

    @Test func aWriteReplacesTheValueThatCouldNotBeRead() {
        let suite = temporary.make()
        suite.set(["nine"], forKey: "keepAwakeScheduleStartHour")
        let defaults = host(over: suite)

        defaults.keepAwakeScheduleStartHour.set(9)

        #expect(suite.object(forKey: "keepAwakeScheduleStartHour") as? Int == 9)
        #expect(defaults.keepAwakeScheduleStartHour.value == 9)
    }

    @Test func aSwitchWrittenByHandAsTextStillReadsAsTheSystemReadsIt() {
        let suite = temporary.make()
        suite.set("YES", forKey: "preventLidCloseSleep")

        #expect(host(over: suite).preventLidCloseSleep.value)
    }

    @Test func analyticsStayOnUnlessARealBooleanTurnsThemOff() {
        let suite = temporary.make()
        suite.set("NO", forKey: "Peering.analyticsEnabled")
        #expect(host(over: suite).analyticsEnabled.value)

        suite.set(false, forKey: "Peering.analyticsEnabled")
        #expect(!host(over: suite).analyticsEnabled.value)
    }

    @Test func theStoresTheHostKeepsElsewhereWriteToTheSameSuite() {
        let suite = temporary.make()
        let defaults = host(over: suite)

        defaults.savedBrightness.save([SavedBrightnessStorage.Entry(displayID: 1, value: 0.5)])
        defaults.pushTokens.save(PushTokenBook(tokens: ["A1": "token"], lastSeenSeconds: [:], now: Date(timeIntervalSince1970: 10)))
        _ = defaults.sleepDisabledClaim.begin(disabling: true)

        #expect(SavedBrightnessStorage(defaults: suite).load() == .value([SavedBrightnessStorage.Entry(displayID: 1, value: 0.5)]))
        #expect(PushTokenBookStorage(defaults: suite).load(now: Date(timeIntervalSince1970: 20)).book.token(for: "A1") == "token")
        #expect(SleepDisabledClaim(defaults: suite).isHeld)
    }
}
