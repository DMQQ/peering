import AppKit
import PeeringKit
import RemoteCore
import SwiftUI

enum HostMenuBarState {
    case setupRequired
    case streaming
    case ready
    case waiting
    case stopped

    var symbol: String {
        switch self {
        case .streaming, .ready, .waiting: return "iphone"
        case .setupRequired: return "exclamationmark.triangle"
        case .stopped: return "iphone.slash"
        }
    }

    /// System semantic colours: the whole glyph carries the state, and a coloured glyph is not a template, so it must be legible on both menu bar appearances.
    var colour: NSColor {
        switch self {
        case .streaming: return .systemGreen
        case .ready: return .systemBlue
        case .waiting: return .labelColor
        case .setupRequired: return .systemOrange
        case .stopped: return .systemRed
        }
    }

    var description: String {
        switch self {
        case .streaming: return String(localized: "A device is connected")
        case .ready: return String(localized: "Hosting, with a paired device")
        case .waiting: return String(localized: "Hosting, with no device paired")
        case .setupRequired: return String(localized: "Setup required")
        case .stopped: return String(localized: "Not hosting")
        }
    }
}

/// macOS draws a menu bar extra as a template and discards symbol tints, so the colour is baked into an NSImage with isTemplate off.
struct HostMenuBarLabel: View {
    let state: HostMenuBarState
    /// A dot on the icon: an update is waiting, and the popover that says so is never opened by someone who does not know to.
    var hasUpdate = false

    var body: some View {
        Image(nsImage: Self.image(for: state, hasUpdate: hasUpdate))
            .accessibilityLabel(hasUpdate ? state.description + ". " + String(localized: "An update is available") : state.description)
    }

    private static func image(for state: HostMenuBarState, hasUpdate: Bool) -> NSImage {
        guard let pears = NSImage(named: "MenuBarPears") else { return NSImage() }
        let size = NSSize(width: 18, height: 18)
        // Drawn in the handler so `labelColor` resolves against the menu bar's appearance each time.
        let image = NSImage(size: size, flipped: false) { rect in
            state.colour.setFill()
            rect.fill()
            pears.draw(in: rect, from: .zero, operation: .destinationIn, fraction: 1)
            if hasUpdate {
                let dot = NSRect(x: rect.maxX - 7, y: rect.maxY - 7, width: 7, height: 7)
                // A ring of clear space around the dot keeps it apart from the glyph beneath.
                let context = NSGraphicsContext.current
                context?.compositingOperation = .destinationOut
                NSColor.black.setFill()
                NSBezierPath(ovalIn: dot.insetBy(dx: -1.5, dy: -1.5)).fill()
                context?.compositingOperation = .sourceOver
                NSColor.systemRed.setFill()
                NSBezierPath(ovalIn: dot).fill()
            }
            return true
        }
        image.isTemplate = false
        return image
    }
}
