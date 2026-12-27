import CoreGraphics
import Foundation
import PeeringKit
import RemoteCore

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

    /// `VirtualDisplay.init` turns the main run loop, so Stop or Quit can run mid-call; the creator compares this before retaining what it made.
    private var creationGeneration: UInt64 = 0

    /// A depth, not a flag: display waits turn the run loop, so one teardown can begin inside another.
    private var teardownDepth = 0
    private var isTearingDown: Bool { teardownDepth > 0 }

    /// The wait inside VirtualDisplay turns the main run loop, so a second add/remove can arrive mid-operation; it is dropped so limit checks and fallback choices stay valid.
    private var isChanging = false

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
    func add(name: String, width: Int, height: Int, startLandscape: Bool) {
        guard !isChanging, !isTearingDown else { return }
        discardDeparted()
        guard hasRoomForAnother() else { return }

        isChanging = true
        defer { isChanging = false }
        let generation = creationGeneration

        let serial = nextSerial
        nextSerial += 1
        let displayName = VirtualDisplayRequest.name(name, serial: serial)

        // On from the ask, not from success: the init turns the run loop, and an ending that arrives inside it has to find this to undo.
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
            keep(display, named: displayName, madeUnder: generation)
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
        guard displays.count < VirtualDisplayManagementSupport.maximumManagedDisplayCount else {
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

    private func keep(_ display: VirtualDisplay, named displayName: String, madeUnder generation: UInt64) {
        guard generation == creationGeneration else {
            _ = display.remove()
            return
        }
        displays.append(display)
        // The private API resets every virtual panel to 800×600 when another one is created.
        // Reassert the chosen mode for the ones already alive.
        for managed in displays { _ = managed.restoreCurrentMode() }
        guard generation == creationGeneration,
              !isTearingDown,
              displays.contains(where: { $0 === display })
        else { return }
        if case .display(let id) = host?.capturingSource, self.display(for: id) != nil {
            host?.applyCaptureSource(.display(id))
        }
        record("Display \u{201C}\(displayName)\u{201D} added \u{00B7} \(display.displayID)")
        host?.coordinator?.refreshCatalog()
        confirmThroughCatalogue(display)
    }

    func rename(displayID: CGDirectDisplayID, name: String) {
        let cleaned = VirtualDisplayRequest.cleanedName(name)
        guard !isTearingDown,
              !cleaned.isEmpty,
              displays.contains(where: { $0.displayID == displayID })
        else { return }
        VirtualDisplay.rename(displayID, to: cleaned)
        host?.coordinator?.refreshCatalog()
    }

    /// If this is the live capture, the stream moves to another display first so removal cannot strand the client on black.
    @discardableResult
    func remove(displayID: CGDirectDisplayID) async -> Bool {
        guard !isChanging,
              !isTearingDown,
              displays.contains(where: { $0.displayID == displayID })
        else {
            return false
        }
        isChanging = true
        defer { isChanging = false }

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

        guard let index = displays.firstIndex(where: { $0.displayID == displayID }) else {
            return false
        }
        guard displays[index].remove() else {
            record("A display did not go away when it was removed", level: .failure)
            return false
        }
        displays.remove(at: index)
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
            guard let self,
                  let index = self.displays.firstIndex(where: { $0.displayID == id })
            else { return }
            self.record("Added display is not offered to the phone; removing it", level: .failure)
            if self.displays[index].remove() {
                self.displays.remove(at: index)
                self.host?.coordinator?.refreshCatalog()
            }
        }
    }

    // MARK: - Teardown

    /// Whether every display is gone. By hand even at quit: the window server collecting a virtual display at exit is an undocumented courtesy.
    func removeDisplaysMadeForPhones() -> Bool {
        // The removal turns the run loop, so an add can arrive inside it: it is refused, or it would be appended to the list being emptied and lost.
        teardownDepth += 1
        defer { teardownDepth -= 1 }
        // A display still being made is dropped by its creator, which compares this before keeping what it made.
        creationGeneration &+= 1
        removeAll()
        return displays.isEmpty
    }

    /// Never lowered again: no display is to be made in a process on its way out.
    func refuseNewDisplaysForQuit() {
        teardownDepth += 1
    }

    private func removeAll() {
        guard !displays.isEmpty else { return }
        displays = displays.filter { display in
            let removed = display.remove()
            if !removed {
                record("A display is still leaving the screen; its removal will be retried", level: .failure)
            }
            return !removed
        }
    }

    /// Clears wrappers kept after a timed-out removal, before the add limit is enforced so a gone display cannot hold a slot.
    private func discardDeparted() {
        let active = Set(VirtualDisplay.activeDisplayIDs())
        displays.removeAll { display in
            guard !active.contains(display.displayID) else { return false }
            _ = display.remove()
            return true
        }
    }
}
