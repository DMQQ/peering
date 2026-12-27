import AppKit
import CoreGraphics
import Foundation
import PeeringKit
import RemoteCore

/// What Privacy Mode needs of the host around it.
@MainActor
protocol PrivacyModeHost: HostLogging {
    /// Privacy is going on, so from here there is something to take back when the phones go.
    func privacyModeWillTurnOn()
    func tellPhones(_ notice: NoticePayload)
}

/// Privacy Mode: this Mac's displays hidden from the room while a phone drives it. A brightness write where it holds, otherwise a cover window the window server keeps out of capture.
/// Whether it is on and what each ask does is ``PrivacyMode``'s answer; this carries it out.
@MainActor
final class PrivacyModeController {
    private var mode = PrivacyMode()
    private let brightness = DisplayPrivacyController()
    private let curtain = DisplayPrivacyCurtain()
    private var displayObserver: NSObjectProtocol?
    private weak var host: PrivacyModeHost?

    var isOn: Bool { mode.isOn }

    func attach(to host: PrivacyModeHost) {
        self.host = host
        // Through a callback because a cover taken back down cannot be reported in the call that raised it.
        curtain.onUncovered = { [weak self] refusals in self?.reportUncovered(refusals) }
    }

    /// What a phone asked for.
    func set(_ on: Bool) {
        perform(on ? mode.turnOn() : mode.turnOff(counted: true))
    }

    /// Off because the session ended, which is not a choice and is not counted as one. False while a display is still dark, so the next ending tries again.
    func endForSession() -> Bool {
        perform(mode.turnOff(counted: false))
        return mode.isTakenBack
    }

    private func perform(_ effects: [PrivacyMode.Effect]) {
        for effect in effects {
            switch effect {
            case .countChange:
                Analytics.track(.privacyModeChanged)
            case .watchDisplays:
                watchDisplays()
            case .stopWatchingDisplays:
                stopWatchingDisplays()
            case .markOn:
                host?.privacyModeWillTurnOn()
            case .cover:
                cover()
            case .restoreBrightness:
                brightness.restore()
                mode.brightnessRestored(leavingDimmed: brightness.dimmedDisplayIDs.count)
            case .liftCurtain:
                curtain.lift()
            case .sayRestored:
                record("Privacy Mode off; displays restored")
            }
        }
    }

    private func record(_ message: LocalizedStringResource, level: HostLogEntry.Level = .info) {
        host?.record(message, level: level)
    }

    /// Works from the display list, not remembered state, since a display attached mid-session must not escape.
    private func cover() {
        let dimmed = (try? brightness.enable()) ?? []
        let active = DisplayPrivacyController.activeDisplayIDs()
        let covered = curtain.cover(PrivacyMode.displaysToCurtain(
            active: active,
            dimmed: dimmed,
            madeHere: Set(active.filter { VirtualDisplay.name(for: $0) != nil })
        ))

        let total = dimmed.count + covered.covered.count
        guard total > 0 else {
            let reason = covered.refused.first?.reason ?? "no display here takes a brightness change"
            record("Could not enable Privacy Mode: \(reason)", level: .failure)
            host?.tellPhones(NoticePayload(
                message: "Privacy Mode could not darken this Mac's displays.",
                symbol: "display.trianglebadge.exclamationmark",
                code: NoticeCode.privacyModeFailed.rawValue
            ))
            return
        }
        // Said as what happened rather than as a success: a Mac with one third-party monitor dims
        // nothing at all and is still private, and a Mac where the cover failed is not.
        record("Privacy Mode on, displays: \(total) (\(dimmed.count) dimmed, \(covered.covered.count) covered)")
        reportUncovered(covered.refused)
    }

    /// Reached twice per enable: for a display no cover could be put on, and from DisplayPrivacyCurtain for a cover taken back down.
    private func reportUncovered(_ refusals: [DisplayPrivacyCurtain.Refusal]) {
        guard !refusals.isEmpty else { return }
        for refusal in refusals {
            record("Privacy Mode could not cover \(refusal.display): \(refusal.reason)", level: .failure)
        }
        host?.tellPhones(NoticePayload(
            message: refusals.count == 1
                ? "One of this Mac's displays is still visible: Privacy Mode could not cover it."
                : "\(refusals.count) of this Mac's displays are still visible: Privacy Mode could not cover them.",
            symbol: "display.trianglebadge.exclamationmark",
            code: NoticeCode.privacyModeUncovered.rawValue
        ))
    }

    /// Nothing else tells the host that the Mac's display list changed.
    private func watchDisplays() {
        guard displayObserver == nil else { return }
        displayObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            // Hopped rather than assumed: keeping the covers up to date is main-actor work,
            // and the queue this notification arrives on is not a promise this file can check.
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.perform(self.mode.displaysChanged())
            }
        }
    }

    private func stopWatchingDisplays() {
        guard let displayObserver else { return }
        NotificationCenter.default.removeObserver(displayObserver)
        self.displayObserver = nil
    }
}
