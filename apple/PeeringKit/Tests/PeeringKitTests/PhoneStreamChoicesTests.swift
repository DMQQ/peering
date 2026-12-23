import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

struct PhoneStreamChoicesTests {
    private func freshDefaults() -> UserDefaults {
        let suite = "PhoneStreamChoicesTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    @Test func nothingChosenAsksOnlyForFullCapture() {
        #expect(PhoneStreamChoices(defaults: freshDefaults()).patch == HostSettings(captureResolution: "full"))
    }

    @Test func aChoiceIsRememberedAndSentOnItsOwn() {
        let defaults = freshDefaults()
        PhoneStreamChoices(defaults: defaults).remember(HostSettings(captureFrameRate: 30))
        let patch = PhoneStreamChoices(defaults: defaults).patch
        #expect(patch == HostSettings(captureResolution: "full", captureFrameRate: 30))
    }

    @Test func rememberingOneChoiceKeepsTheOthers() {
        let defaults = freshDefaults()
        let choices = PhoneStreamChoices(defaults: defaults)
        choices.remember(HostSettings(screenScale: 1))
        choices.remember(HostSettings(captureFrameRate: 30))
        #expect(choices.patch == HostSettings(captureResolution: "full", captureFrameRate: 30, screenScale: 1))
    }

    @Test func macWideFieldsAreNeverRemembered() {
        let defaults = freshDefaults()
        let choices = PhoneStreamChoices(defaults: defaults)
        choices.remember(HostSettings(keepMacAwake: true, keepRunningWithLidClosed: true))
        #expect(choices.patch == HostSettings(captureResolution: "full"))
    }

    @Test func theVideoCodecIsRememberedSoItCanBeChosenWithNoMacConnected() {
        let defaults = freshDefaults()
        PhoneStreamChoices(defaults: defaults).remember(HostSettings(captureCodec: "h264"))
        #expect(PhoneStreamChoices(defaults: defaults).patch == HostSettings(captureResolution: "full", captureCodec: "h264"))
    }
}
