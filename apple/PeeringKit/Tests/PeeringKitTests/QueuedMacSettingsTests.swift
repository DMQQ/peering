import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

struct QueuedMacSettingsTests {
    private let temporary = TemporaryDefaults()

    private func freshDefaults() -> UserDefaults {
        temporary.make()
    }

    @Test func nothingChosenSendsNothing() {
        #expect(QueuedMacSettings(defaults: freshDefaults()).take() == HostSettings())
    }

    @Test func choicesAddUpAndTheLaterOneWins() {
        let defaults = freshDefaults()
        let queue = QueuedMacSettings(defaults: defaults)
        queue.add(HostSettings(keepMacAwake: true, keepAwakeStartHour: 7))
        queue.add(HostSettings(keepMacAwake: false, keepRunningWithLidClosed: true))
        #expect(QueuedMacSettings(defaults: defaults).take() == HostSettings(keepMacAwake: false, keepAwakeStartHour: 7, keepRunningWithLidClosed: true))
    }

    @Test func whatWasSentIsNotSentAgain() {
        let queue = QueuedMacSettings(defaults: freshDefaults())
        queue.add(HostSettings(keepAwakeOnBattery: true))
        _ = queue.take()
        #expect(queue.take() == HostSettings())
    }

    @Test func whatWaitedGoesOutTogetherWithTheStreamChoices() {
        let queue = QueuedMacSettings(defaults: freshDefaults())
        queue.add(HostSettings(keepRunningWithLidClosed: true))
        #expect(queue.take(with: HostSettings(captureFrameRate: 30)) == HostSettings(captureFrameRate: 30, keepRunningWithLidClosed: true))
    }

    @Test func streamChoicesAndActionsAreNotQueued() {
        let queue = QueuedMacSettings(defaults: freshDefaults())
        queue.add(HostSettings(captureFrameRate: 30, sleepNow: true))
        #expect(queue.take() == HostSettings())
    }
}
