import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

@Suite("Choices queued for a Mac do not erase bytes this build could not read")
struct QueuedMacSettingsUnreadableTests {
    private let temporary = TemporaryDefaults()
    private let key = QueuedMacSettings.key
    /// A later build's shape: a switch this build reads as a Bool, written as a word.
    private let newerShape = Data(#"{"keepMacAwake":"untilUnplugged"}"#.utf8)

    private func defaultsHoldingNewerShape() -> UserDefaults {
        let defaults = temporary.make()
        defaults.set(newerShape, forKey: key)
        return defaults
    }

    @Test func whatWaitsIsReportedAsUnreadableAndLeftWhereItIs() {
        let defaults = defaultsHoldingNewerShape()

        #expect(DefaultsSlot<HostSettings>(key: key, defaults: defaults).load().value == nil)
        #expect(QueuedMacSettings.decode(newerShape) == HostSettings())
        #expect(defaults.data(forKey: key) == newerShape)
        #expect(defaults.object(forKey: key + ".unreadable") == nil)
    }

    @Test func aChoiceAddedOverThemKeepsThemAside() {
        let defaults = defaultsHoldingNewerShape()
        let queue = QueuedMacSettings(defaults: defaults)

        queue.add(HostSettings(keepAwakeOnBattery: true))

        #expect(defaults.data(forKey: key + ".unreadable") == newerShape)
        #expect(queue.take() == HostSettings(keepAwakeOnBattery: true))
    }

    @Test func sendingWhatWaitsKeepsThemAsideBeforeForgetting() {
        let defaults = defaultsHoldingNewerShape()

        #expect(QueuedMacSettings(defaults: defaults).take() == HostSettings())

        #expect(defaults.data(forKey: key + ".unreadable") == newerShape)
        #expect(defaults.object(forKey: key) == nil)
    }

    @Test func sendingAReadableQueueLeavesNoSideCopy() {
        let defaults = temporary.make()
        let queue = QueuedMacSettings(defaults: defaults)
        queue.add(HostSettings(keepMacAwake: true))

        #expect(queue.take() == HostSettings(keepMacAwake: true))

        #expect(defaults.object(forKey: key) == nil)
        #expect(defaults.object(forKey: key + ".unreadable") == nil)
    }
}
