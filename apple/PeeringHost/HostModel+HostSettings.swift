import Foundation
import RemoteCore
import os

private let hostSettingsLog = Logger(subsystem: "pl.dmq.peering.host", category: "settings")

extension HostModel {
    func wireHostSettings(of server: HostServer) {
        server.callbacks.onHostSettings = { [weak self] clientKey, patch, reply in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let patch { await self.applyHostSettings(patch, from: clientKey) }
                reply(self.currentHostSettings())
            }
        }
        server.callbacks.onHostSettingsClientLeft = { [weak self] clientKey in
            Task { @MainActor [weak self] in self?.restoreStoredStreamSettings(afterLeaving: clientKey) }
        }
    }

    /// The settings as a phone should see them: the stream values in force now, which are the phone's own while it streams.
    func currentHostSettings() -> HostSettings {
        HostSettings(
            captureResolution: captureResolution.rawValue,
            captureFrameRate: captureFrameRate.rawValue,
            captureCodec: captureCodec.rawValue,
            screenScale: largerText.level,
            screenScaleSteps: screenScaleSteps(),
            keepMacAwake: preventLidCloseSleep,
            keepAwakeOnBattery: keepAwakeOnBattery,
            keepAwakeScheduleEnabled: keepAwakeScheduleEnabled,
            keepAwakeStartHour: keepAwakeStartHour,
            keepAwakeEndHour: keepAwakeEndHour,
            wakeScheduleHour: wakeScheduleHour,
            keepRunningWithLidClosed: keepRunningWithLidClosed,
            lidCloseRuleInstalled: lidCloseRuleInstalled
        )
    }

    func applyHostSettings(_ patch: HostSettings, from clientKey: Data?) async {
        if patch.carriesStreamPreferences { applyStreamPreferences(patch, from: clientKey) }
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

    /// Held for the length of the sender's session and never written down, so the Mac's own choice is what comes back when the phone leaves.
    private func applyStreamPreferences(_ patch: HostSettings, from clientKey: Data?) {
        streamPreferenceOwner = clientKey
        var changesFormat = false
        if let raw = patch.captureResolution, let resolution = CaptureResolution(rawValue: raw), resolution != captureResolution {
            captureResolution = resolution
            changesFormat = true
        }
        if let raw = patch.captureFrameRate, let rate = CaptureFrameRate(rawValue: raw), rate != captureFrameRate {
            captureFrameRate = rate
            changesFormat = true
        }
        if changesFormat { applyCaptureFormat() }
        if let level = patch.screenScale {
            largerText.sessionLevel = max(level, 0)
            updateLargerText()
        }
    }

    func restoreStoredStreamSettings(afterLeaving clientKey: Data?) {
        guard let owner = streamPreferenceOwner, owner == clientKey else { return }
        streamPreferenceOwner = nil
        captureResolution = Self.storedCaptureResolution()
        captureFrameRate = Self.storedCaptureFrameRate()
        applyCaptureFormat()
        largerText.sessionLevel = nil
        updateLargerText()
    }

    /// The same setters the Mac's own rows call, so a change from the phone is stored and acted on exactly as one made here.
    private func applyMacWideSettings(_ patch: HostSettings) {
        if let on = patch.keepMacAwake { setPreventLidCloseSleep(on) }
        if let on = patch.keepAwakeOnBattery { setKeepAwakeOnBattery(on) }
        if let on = patch.keepAwakeScheduleEnabled { setKeepAwakeSchedule(enabled: on) }
        if patch.keepAwakeStartHour != nil || patch.keepAwakeEndHour != nil {
            setKeepAwakeHours(start: patch.keepAwakeStartHour ?? keepAwakeStartHour, end: patch.keepAwakeEndHour ?? keepAwakeEndHour)
        }
        if let raw = patch.captureCodec, let codec = VideoCodec(rawValue: raw) { setCaptureCodec(codec) }
    }

    /// Switching it on the first time installs a rule, which takes an administrator password typed at the Mac. Nobody at a phone can type it, and a dialog left open on an empty room helps no one.
    private func applyLidCloseRequest(_ wanted: Bool) async {
        if wanted, lidCloseRuleInstalled != true {
            record("A phone asked to keep this Mac running with the lid closed, but that needs a one-time password here first", level: .failure)
            return
        }
        await setKeepRunningWithLidClosed(wanted)
    }
}
