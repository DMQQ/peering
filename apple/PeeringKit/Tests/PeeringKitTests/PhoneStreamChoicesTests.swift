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

    @Test func nothingChosenSendsNothingSoTheMacKeepsItsOwnValues() {
        #expect(PhoneStreamChoices(defaults: freshDefaults()).patch == nil)
    }

    @Test func aChoiceIsRememberedAndSentOnItsOwn() {
        let defaults = freshDefaults()
        PhoneStreamChoices(defaults: defaults).remember(HostSettings(captureFrameRate: 30))
        let patch = PhoneStreamChoices(defaults: defaults).patch
        #expect(patch == HostSettings(captureFrameRate: 30))
    }

    @Test func rememberingOneChoiceKeepsTheOthers() {
        let defaults = freshDefaults()
        let choices = PhoneStreamChoices(defaults: defaults)
        choices.remember(HostSettings(captureResolution: "half", screenScale: 1))
        choices.remember(HostSettings(captureFrameRate: 30))
        #expect(choices.patch == HostSettings(captureResolution: "half", captureFrameRate: 30, screenScale: 1))
    }

    @Test func macWideFieldsAreNeverRemembered() {
        let defaults = freshDefaults()
        let choices = PhoneStreamChoices(defaults: defaults)
        choices.remember(HostSettings(keepMacAwake: true, keepRunningWithLidClosed: true))
        #expect(choices.patch == nil)
    }

    @Test func theVideoCodecIsRememberedSoItCanBeChosenWithNoMacConnected() {
        let defaults = freshDefaults()
        PhoneStreamChoices(defaults: defaults).remember(HostSettings(captureCodec: "h264"))
        #expect(PhoneStreamChoices(defaults: defaults).patch == HostSettings(captureCodec: "h264"))
    }
}
