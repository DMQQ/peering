import Foundation
import PeeringKit
import RemoteCore
import os

private let hostSettingsLog = Logger(subsystem: "pl.dmq.peering.host", category: "settings")

extension HostModel {
    func wireHostSettings(of server: HostServer, generation: Listening.Generation) {
        server.callbacks.onHostSettings = { [weak self] clientKey, patch, reply in
            Task { @MainActor [weak self] in
                guard let self else { return }
                // A change asked for by a session of a server since stopped is dropped: a size or a stream setting would be held with no session left to give it back.
                if let patch, self.isCurrentServer(generation) { await self.applyHostSettings(patch, from: clientKey, of: generation) }
                reply(self.currentHostSettings())
            }
        }
        // A stopped server's sessions end late. By then the stop has given the choices back, and what the same phone chose since is the next server's: this finds nothing of its own.
        server.callbacks.onHostSettingsClientLeft = { [weak self] clientKey in
            Task { @MainActor [weak self] in
                guard let self, self.streamSettings.phoneLeft(clientKey, of: generation) else { return }
                self.streamDefaultsCameBack()
            }
        }
    }

    /// The settings as a phone should see them: the stream values in force now, which are the phone's own while it streams.
    func currentHostSettings() -> HostSettings {
        HostSettings(
            captureResolution: streamSettings.resolution.rawValue,
            captureFrameRate: streamSettings.frameRate.rawValue,
            captureCodec: captureCodec.rawValue,
            screenScale: largerText.level,
            screenScaleSteps: screenScaleSteps(),
            keepMacAwake: sleepPrevention.preventLidCloseSleep,
            keepAwakeOnBattery: sleepPrevention.keepAwakeOnBattery,
            keepAwakeScheduleEnabled: sleepPrevention.keepAwakeScheduleEnabled,
            keepAwakeStartHour: sleepPrevention.keepAwakeStartHour,
            keepAwakeEndHour: sleepPrevention.keepAwakeEndHour,
            wakeScheduleHour: sleepPrevention.dailyWake.hour,
            keepRunningWithLidClosed: sleepPrevention.lidClose.isOn,
            lidCloseRuleInstalled: sleepPrevention.lidClose.ruleInstalled
        )
    }

    private func applyHostSettings(_ patch: HostSettings, from clientKey: Data?, of generation: Listening.Generation) async {
        if patch.carriesStreamPreferences { applyStreamPreferences(patch, from: clientKey, of: generation) }
        applyMacWideSettings(patch)
        if let wanted = patch.keepRunningWithLidClosed { await applyLidCloseRequest(wanted) }
        if patch.sleepNow == true { sleepMacNow() }
    }

    /// `pmset sleepnow` needs no administrator rights. The phone loses its session as the Mac goes down, which is why it asks first.
    private func sleepMacNow() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = ["sleepnow"]
        do { try process.run() } catch { hostSettingsLog.error("could not put the Mac to sleep: \(error)") }
    }

    /// Held for the length of the sender's session and never written down, so the defaults are what come back when the phone leaves.
    private func applyStreamPreferences(_ patch: HostSettings, from clientKey: Data?, of generation: Listening.Generation) {
        if streamSettings.phone(clientKey, of: generation, chose: patch) { applyCaptureFormat() }
        if let level = patch.screenScale {
            largerText.phoneChose(level: level)
            updateLargerText()
        }
    }

    /// At a stop the choices go back at once, not when the stopped server's sessions get round to ending: by then the same phone can be back under the next server with a choice of its own.
    func giveBackStreamPreferencesForStop() {
        if streamSettings.serverStopped() { streamDefaultsCameBack() }
    }

    /// The phone that chose is gone, and the larger text it chose goes with its size and rate.
    private func streamDefaultsCameBack() {
        applyCaptureFormat()
        largerText.phoneChoiceEnded()
        updateLargerText()
    }

    /// The same setters the Mac's own rows call, so a change from the phone is stored and acted on exactly as one made here.
    private func applyMacWideSettings(_ patch: HostSettings) {
        if let on = patch.keepMacAwake { sleepPrevention.setPreventLidCloseSleep(on) }
        if let on = patch.keepAwakeOnBattery { sleepPrevention.setKeepAwakeOnBattery(on) }
        if let on = patch.keepAwakeScheduleEnabled { sleepPrevention.setKeepAwakeSchedule(enabled: on) }
        if patch.keepAwakeStartHour != nil || patch.keepAwakeEndHour != nil {
            sleepPrevention.setKeepAwakeHours(
                start: patch.keepAwakeStartHour ?? sleepPrevention.keepAwakeStartHour,
                end: patch.keepAwakeEndHour ?? sleepPrevention.keepAwakeEndHour
            )
        }
        if let raw = patch.captureCodec, let codec = VideoCodec(rawValue: raw) { setCaptureCodec(codec) }
    }

    /// Switching it on the first time installs a rule, which takes an administrator password typed at the Mac. Nobody at a phone can type it, and a dialog left open on an empty room helps no one.
    private func applyLidCloseRequest(_ wanted: Bool) async {
        if wanted, sleepPrevention.lidClose.ruleInstalled != true {
            record("A phone asked to keep this Mac running with the lid closed, but that needs a one-time password here first", level: .failure)
            return
        }
        await sleepPrevention.lidClose.set(wanted)
    }
}
