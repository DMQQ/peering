import AppKit
import SwiftUI

/// The status item and its popover. An `NSPopover` is centred under the item and draws its own
/// arrow, which `MenuBarExtra`'s window style can do neither of.
@MainActor
final class MenuBarController: NSObject, NSPopoverDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private var dropTarget: StatusItemDropTarget?
    private var outsideClicks: Any?

    init(model: HostModel, updater: Updater) {
        super.init()
        configureButton(model: model, updater: updater)
        configurePopover(model: model, updater: updater)
    }

    private func configureButton(model: HostModel, updater: Updater) {
        statusItem.autosaveName = "pl.dmq.peering.host.statusItem"
        guard let button = statusItem.button else { return }
        button.target = self
        button.action = #selector(toggle)
        button.setAccessibilityLabel(String(localized: "Peering"))

        let label = PassthroughHostingView(rootView: MenuBarStatusLabel().environment(model).environment(updater))
        label.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: button.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: button.centerYAnchor),
        ])
        // The button has no intrinsic size of its own, so a variable length would collapse.
        statusItem.length = label.fittingSize.width + 8

        // The popover opens on a drop so the person sees what became of it.
        let target = StatusItemDropTarget(button: button) { [weak self, model] urls in
            self?.reveal()
            Task { await model.sendToPhone(urls, via: .drop) }
        }
        dropTarget = target
        if !target.attach() {
            DispatchQueue.main.async { _ = target.attach() }
        }
    }

    private func configurePopover(model: HostModel, updater: Updater) {
        popover.behavior = .transient
        popover.delegate = self
        popover.animates = true
        popover.appearance = NSAppearance(named: .darkAqua)
        let content = HostMenuBarContent()
            .environment(model)
            .environment(updater)
            .environment(\.dismissMenuBar, DismissMenuBar { [weak self] in self?.popover.performClose(nil) })
            .preferredColorScheme(.dark)
        let controller = NSHostingController(rootView: content)
        controller.sizingOptions = .preferredContentSize
        popover.contentViewController = controller
    }

    @objc private func toggle() {
        if popover.isShown {
            popover.performClose(nil)
        } else {
            show()
        }
    }

    /// Opens the popover if it is shut, to show the result of something done from outside it.
    func reveal() {
        guard !popover.isShown else { return }
        show()
    }

    private func show() {
        if let button = statusItem.button, button.window != nil {
            // An accessory app is not active when its status item is clicked, and an inactive app's popover never becomes key, so text fields would not take focus.
            NSApp.activate(ignoringOtherApps: true)
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
            closeOnOutsideClick()
        }
    }

    /// `.transient` only sees outside clicks while the app is active, and macOS often refuses an accessory app that activation, so the popover stayed open.
    private func closeOnOutsideClick() {
        guard outsideClicks == nil else { return }
        outsideClicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in self?.popover.performClose(nil) }
        }
    }

    func popoverDidClose(_ notification: Notification) {
        if let outsideClicks { NSEvent.removeMonitor(outsideClicks) }
        outsideClicks = nil
    }
}

/// Reads the state in its own body: an `@Observable` read there is what invalidates the label.
private struct MenuBarStatusLabel: View {
    @Environment(HostModel.self) private var model
    @Environment(Updater.self) private var updater

    var body: some View {
        HostMenuBarLabel(state: model.menuBarState, hasUpdate: updater.availableVersion != nil)
    }
}

/// Lets clicks fall through to the status item's button underneath.
private final class PassthroughHostingView<Content: View>: NSHostingView<Content> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
