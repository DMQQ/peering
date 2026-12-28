import CoreGraphics
import Foundation
import PeeringKit
import RemoteCore
import os

private let managerLog = Logger(subsystem: "pl.dmq.peering.host", category: "virtual-display")

/// What the displays made for phones need of the host around them.
@MainActor
protocol VirtualDisplayHost: HostLogging {
    var capturingSource: CaptureSource? { get }
    var coordinator: VideoCoordinator? { get }
    var catalog: CaptureCatalog? { get }
    /// Re-requests a source so the stream re-reads its size.
    func applyCaptureSource(_ source: CaptureSource)
    /// A display is about to be made, so from here there is one to take back when the phones go.
    func displayWillBeMadeForPhone()
}

/// The displays made at a phone's request. Session-scoped: they go when the phones go, and when the host stops or quits, through ``removeDisplaysMadeForPhones()``.
@MainActor
final class VirtualDisplayManager {
    private var displays: [VirtualDisplay] = []

    /// The management path derives a distinct product from this too: the window server accepted serial-only identities but reset their modes to 800 by 600. Never reuses a serial, to avoid racing the window server teardown.
    private var nextSerial: UInt32 = 1

    /// A display takes seconds to come and to go, and the main actor does other work meanwhile: a second request, a phone leaving, a quit.
    private var turns = VirtualDisplayTurns()

    /// Made and not yet on screen. Here too, so that phones leaving meanwhile take it with them.
    private var beingMade: VirtualDisplay?

    /// Let go of and perhaps still on screen, so they count towards the limit until the window server drops them.
    private var leaving: [VirtualDisplay] = []

    private weak var host: VirtualDisplayHost?

    func attach(to host: VirtualDisplayHost) {
        self.host = host
    }

    private func record(_ message: LocalizedStringResource, level: HostLogEntry.Level = .info) {
        host?.record(message, level: level)
    }

    /// nil for a display this host did not make.
    func display(for displayID: CGDirectDisplayID) -> VirtualDisplay? {
        displays.first { $0.displayID == displayID }
    }

    var firstDisplayID: CGDirectDisplayID? { displays.first?.displayID }

    /// Failures are logged, not reported back: a RemoteCommand has no reply shape.
    func add(name: String, width: Int, height: Int, startLandscape: Bool) async {
        guard turns.mayChange else {
            return managerLog.notice("a display was asked for while another was changing, or during a quit; ignored")
        }
        discardDeparted()
        guard hasRoomForAnother(), let making = turns.beginMaking() else { return }
        defer { turns.end() }

        let serial = nextSerial
        nextSerial += 1
        let displayName = VirtualDisplayRequest.name(name, serial: serial)

        // On from the ask, not from success: an ending that comes while the display is being made has to find this to undo.
        host?.displayWillBeMadeForPhone()
        do {
            let display = try VirtualDisplay(
                size: VirtualDisplayRequest.size(width: width, height: height),
                name: displayName,
                startLandscape: startLandscape,
                serialNumber: serial,
                productID: 0x5044 &+ serial,
                isPhoneManaged: true
            )
            beingMade = display
            await display.settle()
            // The ending that made it unwanted has taken it already.
            guard turns.isWanted(making) else { return }
            beingMade = nil
            await keep(display, named: displayName, making: making)
        } catch {
            Analytics.failed(error, in: .display)
            record("Could not add a display: \(HostFailureText.resource(for: error))", level: .failure)
        }
    }

    private func hasRoomForAnother() -> Bool {
        guard VirtualDisplay.isAvailable else {
            record(
                "Could not add a display: this Mac's system software does not have the virtual display API.",
                level: .failure
            )
            return false
        }
        guard displays.count + leaving.count < VirtualDisplayManagementSupport.maximumManagedDisplayCount else {
            record(
                """
                Could not add a display: already at the limit of \
                \(VirtualDisplayManagementSupport.maximumManagedDisplayCount) added displays.
                """,
                level: .failure
            )
            return false
        }
        return true
    }

    private func keep(_ display: VirtualDisplay, named displayName: String, making: VirtualDisplayTurns.Making) async {
        displays.append(display)
        // The private API resets every virtual panel to 800×600 when another one is created.
        // Reassert the chosen mode for the ones already alive.
        for managed in displays { await managed.restoreCurrentMode() }
        guard turns.isWanted(making) else { return }
        if case .display(let id) = host?.capturingSource, self.display(for: id) != nil {
            host?.applyCaptureSource(.display(id))
        }
        record("Display \u{201C}\(displayName)\u{201D} added \u{00B7} \(display.displayID)")
        host?.coordinator?.refreshCatalog()
        confirmThroughCatalogue(display)
    }

    func rename(displayID: CGDirectDisplayID, name: String) {
        let cleaned = VirtualDisplayRequest.cleanedName(name)
        guard !cleaned.isEmpty,
              displays.contains(where: { $0.displayID == displayID })
        else { return }
        VirtualDisplay.rename(displayID, to: cleaned)
        host?.coordinator?.refreshCatalog()
    }

    /// If this is the live capture, the stream moves to another display first so removal cannot strand the client on black.
    @discardableResult
    func remove(displayID: CGDirectDisplayID) async -> Bool {
        guard displays.contains(where: { $0.displayID == displayID }), turns.beginRemoving() else {
            managerLog.notice("display \(displayID, privacy: .public) was not removed: not one made here, or another was changing")
            return false
        }
        defer { turns.end() }

        if host?.capturingSource == .display(displayID), let coordinator = host?.coordinator {
            guard let fallbackID = VirtualDisplay.activeDisplayIDs().first(where: { $0 != displayID }) else {
                record("Could not remove the display: there is no other display to show", level: .failure)
                return false
            }
            do {
                try await coordinator.switchSource(.display(fallbackID))
            } catch {
                Analytics.failed(error, in: .display)
                record("Could not move the picture before removing the display: \(HostFailureText.resource(for: error))", level: .failure)
                return false
            }
        }

        guard let display = display(for: displayID) else { return false }
        guard await display.remove() else {
            record("A display did not go away when it was removed", level: .failure)
            return false
        }
        displays.removeAll { $0 === display }
        host?.coordinator?.refreshCatalog()
        return true
    }

    /// A mode switch is invisible to the display-added/removed notification, so the source is re-requested to make the stream re-read the new size.
    func deviceTurned(landscape: Bool) {
        guard case .display(let id) = host?.capturingSource,
              let target = display(for: id),
              target.setOrientation(landscape: landscape)
        else { return }
        host?.applyCaptureSource(.display(id))
    }

    /// Draws `enlarged` at the phone's size choice and every other display here at its own size. True when a mode changed, so the caller re-reads the stream's size.
    func setTextStep(_ level: Int, on enlarged: VirtualDisplay?) -> Bool {
        var changed = false
        for display in displays where display.setTextStep(display === enlarged ? level : 0) {
            changed = true
        }
        return changed
    }

    /// The ScreenCaptureKit catalogue can lag behind the window server. Retry, and do not leave an
    /// invisible display consuming one of the slots.
    private func confirmThroughCatalogue(_ display: VirtualDisplay) {
        let id = display.displayID
        Task { @MainActor [weak self] in
            for _ in 0..<12 {
                guard let self,
                      self.displays.contains(where: { $0.displayID == id })
                else { return }
                if self.host?.catalog?.descriptor(for: .display(id)) != nil { return }
                self.host?.coordinator?.refreshCatalog()
                try? await Task.sleep(for: .milliseconds(500))
            }
            guard let self, let unseen = self.display(for: id) else { return }
            self.record("Added display is not offered to the phone; removing it", level: .failure)
            guard await unseen.remove() else { return }
            self.displays.removeAll { $0 === unseen }
            self.host?.coordinator?.refreshCatalog()
        }
    }

    // MARK: - Teardown

    /// Whether every display is gone. By hand even at quit: the window server collecting a virtual display at exit is an undocumented courtesy.
    /// Every one is let go of before this returns. Seeing them off the screen takes longer and is waited for here only by a quit; otherwise they are still owed, and a later ending that finds them gone says so.
    func removeDisplaysMadeForPhones() -> Bool {
        turns.phonesLeft()
        let going = displays + [beingMade].compactMap(\.self)
        displays = []
        beingMade = nil
        for display in going { display.release() }
        leaving += going
        if turns.isQuitting {
            leaving.removeAll { $0.removeNow() }
        } else {
            forgetDeparted(from: &leaving)
            Task { await seeOff(going) }
        }
        return leaving.isEmpty
    }

    /// Never lowered again: no display is to be made in a process on its way out.
    func refuseNewDisplaysForQuit() {
        turns.quit()
    }

    private func seeOff(_ going: [VirtualDisplay]) async {
        for display in going {
            if await display.remove() {
                leaving.removeAll { $0 === display }
            } else {
                record("A display is still leaving the screen; its removal will be retried", level: .failure)
            }
        }
    }

    /// Before the limit is enforced, so that a display gone since its removal timed out holds no slot.
    private func discardDeparted() {
        forgetDeparted(from: &displays)
        forgetDeparted(from: &leaving)
    }

    private func forgetDeparted(from list: inout [VirtualDisplay]) {
        let active = Set(VirtualDisplay.activeDisplayIDs())
        list.removeAll { !active.contains($0.displayID) && $0.removeNow() }
    }
}
