import Foundation
import RemoteCore
import Testing

@testable import PeeringKit

struct ReportedMacSettingsTests {
    private let temporary = TemporaryDefaults()

    /// The report behind this: a switch turned on, sent to the Mac on connecting, and shown off again on coming back to the settings.
    @Test func aChoiceTheMacTookIsStillShownAfterTheSessionEnds() {
        let defaults = temporary.make()
        let queue = QueuedMacSettings(defaults: defaults)
        queue.add(HostSettings(keepMacAwake: true))
        let macNow = HostSettings(keepMacAwake: false, keepAwakeStartHour: 8).applying(queue.take())
        ReportedMacSettings(defaults: defaults).remember(macNow, forHost: "studio")

        let shown = ShownMacSettings(live: nil, waiting: HostSettings(), reported: ReportedMacSettings(defaults: defaults).settings(ofHost: "studio"))

        #expect(shown[\.keepMacAwake] == true)
        #expect(shown[\.keepAwakeStartHour] == 8)
    }

    @Test func aWaitingChoiceIsShownOverWhatTheMacLastSaid() {
        let shown = ShownMacSettings(
            live: nil, waiting: HostSettings(keepMacAwake: false),
            reported: HostSettings(keepMacAwake: true, keepAwakeOnBattery: true)
        )
        #expect(shown[\.keepMacAwake] == false)
        #expect(shown[\.keepAwakeOnBattery] == true)
    }

    @Test func aConnectedMacHasTheLastWord() {
        let shown = ShownMacSettings(
            live: HostSettings(keepMacAwake: false), waiting: HostSettings(keepMacAwake: true), reported: HostSettings(keepMacAwake: true)
        )
        #expect(shown[\.keepMacAwake] == false)
    }

    @Test func oneMacsSettingsAreNotShownForAnotherAndGoWithIt() {
        let reported = ReportedMacSettings(defaults: temporary.make())
        reported.remember(HostSettings(keepMacAwake: true), forHost: "studio")
        reported.remember(HostSettings(keepMacAwake: false), forHost: "laptop")
        #expect(reported.settings(ofHost: "studio")?.keepMacAwake == true)

        reported.forget("studio")

        #expect(reported.settings(ofHost: "studio") == nil)
        #expect(reported.settings(ofHost: "laptop")?.keepMacAwake == false)
    }
}
