import CoreGraphics
import Foundation
import PeeringKit
import os

private let virtualDisplayLog = Logger(subsystem: "pl.dmq.peering.host", category: "capture")

/// A software monitor shaped like the phone, offered as an ordinary CaptureSource/display(_:).
/// Private API (CGVirtualDisplay, no header), host-only: the DMG is notarised outside the App Store, but Peering, PeeringKit and RemoteCore must never reach for it.
/// Differences from the widely copied header, read back with class_copyMethodList on macOS 27:
/// - setTerminalID: does not exist; sending it raises an uncatchable NSException. The field is setSerialNumber:.
/// - hiDPI does not make a display denser (1720x3728 with an 860x1864 mode came back as 1x points). The mode is the size.
/// - There is no alloc: initWithDescriptor: allocates and initialises, and the result is the display lifetime.
/// The display lives exactly as long as this object, so any other strong reference (a proxy, a captured closure, a lazy property) leaves a monitor the user cannot remove.
final class VirtualDisplay {
    enum Failure: LocalizedError {
        case unavailable
        case refused(CGSize)

        var errorDescription: String? { message.englishText }

        var message: LocalizedStringResource {
            switch self {
            case .unavailable:
                "This Mac's system software does not have the virtual display API."
            case .refused(let size):
                "The system refused a \(Int(size.width))×\(Int(size.height)) virtual display."
            }
        }
    }

/// Points equal pixels on purpose: the stream is sized from CGDisplayPixelsWide, which on Retina answers in points, so a 2x backing would stream at half its pixels. At 1x it arrives at 1290x2796, pixel for pixel.
/// A default, since the switch is thrown whether or not a phone is connected. init(size:name:startLandscape:) defaults to landscape, which suits working on it.
    static let phoneShaped = CGSize(width: 1290, height: 2796)

/// Asked before the switch is offered and before a phone's request is acted on, so a macOS that removes a class shows a switch that says so; a lookup, not a probe.
/// Every selector this file sends is looked up too: nothing checks a bitcast protocol, so one renamed by a later macOS would be an uncatchable exception on the main thread, and this way it reads as no API.
    static let isAvailable: Bool = {
        guard let descriptorClass, let displayClass, let settingsClass, let modeClass else { return false }
        let sent: [(owner: AnyClass, selectors: [Selector])] = [
            (descriptorClass, [
                #selector(DescriptorWriting.put(queue:)), #selector(DescriptorWriting.put(name:)),
                #selector(DescriptorWriting.put(maxPixelsWide:)), #selector(DescriptorWriting.put(maxPixelsHigh:)),
                #selector(DescriptorWriting.put(sizeInMillimeters:)), #selector(DescriptorWriting.put(serialNumber:)),
                #selector(DescriptorWriting.put(productID:)), #selector(DescriptorWriting.put(vendorID:)),
            ]),
            (settingsClass, [#selector(SettingsWriting.put(modes:))]),
            (displayClass, [
                // #selector cannot name a protocol's initialiser, so these two are spelt as in the protocols below.
                NSSelectorFromString("initWithDescriptor:"),
                #selector(DisplayReading.apply(settings:)), #selector(DisplayReading.displayID),
            ]),
            (modeClass, [NSSelectorFromString("initWithWidth:height:refreshRate:")]),
        ]
        let missing = sent.flatMap { owner, selectors in
            selectors.filter { !class_respondsToSelector(owner, $0) }.map { "\(owner) \($0)" }
        }
        guard missing.isEmpty else {
            virtualDisplayLog.error("the virtual display API has changed, so it is not offered; missing \(missing.joined(separator: ", "), privacy: .public)")
            return false
        }
        return true
    }()

    let displayID: CGDirectDisplayID

/// Portrait first regardless of start orientation; setOrientation(landscape:) switches between exactly these two pixel sizes.
    let portraitPixelSize: CGSize
    let landscapePixelSize: CGSize

    /// How many steps smaller than made, for the phone's size slider. See `setTextStep(_:)`.
    var textStep = 0

/// So a repeated report of the same orientation is not a second mode switch.
    private(set) var isLandscape: Bool

/// Advisory: CGGetActiveDisplayList can report only the built-in panel for the whole wait while the display is already real.
    private(set) var appearedInList = false

/// AnyObject because the class is in no header the compiler can see.
    private var display: AnyObject?

/// NSScreen cannot be relied on to adopt a virtual display (a process that read NSScreen.screens before it existed never sees it), so without this the catalogue would offer it as Display 13.
    private static let names = DisplayNames()

    static func name(for displayID: CGDirectDisplayID) -> String? {
        names.name(for: displayID)
    }

    /// Excludes the Mac settings switch display, so it does not consume one of the three extra slots or grow rename/remove controls that could disagree with the switch.
    static func isPhoneManaged(_ displayID: CGDirectDisplayID) -> Bool {
        names.isPhoneManaged(displayID)
    }

    /// No live rename exists on CGVirtualDisplay (setName: is descriptor-only), so this only changes the registry; NSScreen never adopts a virtual display, so the registry is the only name the catalogue reads.
    static func rename(_ displayID: CGDirectDisplayID, to name: String) {
        names.record(displayID, name: name)
    }

/// size is always read as portrait: setOrientation(landscape:) switches between the two modes registered on this one display. Throws only if the window server refuses the display, and a failure releases what was made. It is not on screen before ``settle()`` returns.
    init(
        size: CGSize = VirtualDisplay.phoneShaped,
        name: String = "Peering Phone Display",
        startLandscape: Bool = true,
        serialNumber: UInt32 = 1,
        productID: UInt32 = 0x5045,
        isPhoneManaged: Bool = false
    ) throws {
        guard Self.isAvailable,
              let descriptorClass = Self.descriptorClass,
              let displayClass = Self.displayClass,
              let settingsClass = Self.settingsClass,
              let modeClass = Self.modeClass
        else { throw Failure.unavailable }

// Built here, not as lazy statics: a static holding a bitcast of a missing class would pass nil to initWithDescriptor: and crash far from the cause.
        let displayFactory = unsafeBitCast(displayClass, to: DisplayCreating.Type.self)
        let modeFactory = unsafeBitCast(modeClass, to: ModeCreating.Type.self)

        let portraitWidth = UInt32(max(2, size.width.rounded(.down)))
        let portraitHeight = UInt32(max(2, size.height.rounded(.down)))
        let portrait = CGSize(width: CGFloat(portraitWidth), height: CGFloat(portraitHeight))
        let landscape = CGSize(width: CGFloat(portraitHeight), height: CGFloat(portraitWidth))
        self.portraitPixelSize = portrait
        self.landscapePixelSize = landscape

        let descriptorObject = descriptorClass.init()
        let descriptor = unsafeBitCast(descriptorObject, to: DescriptorWriting.self)
        descriptor.put(queue: .main)
        descriptor.put(name: name as NSString)
// The ceiling either mode may be asked for (the longer side), so a rotation is a mode switch and never a resize past the described panel.
        let longSide = max(portraitWidth, portraitHeight)
        descriptor.put(maxPixelsWide: longSide)
        descriptor.put(maxPixelsHigh: longSide)
// Physical size is cosmetic and measured as ignored, but a descriptor missing a documented field can fail to appear at all.
        descriptor.put(sizeInMillimeters: Self.millimetres(for: portrait))
// Identity: fixed serial/product keep the lone display recognisable across launches; callers making several pass distinct pairs, because serials alone reset every panel to 800x600 while distinct products preserve the modes. See HostModel+VirtualDisplayManagement.swift.
        descriptor.put(serialNumber: serialNumber)
        descriptor.put(productID: productID) // 0x5045 is "PE", and the first display's own number.
        descriptor.put(vendorID: 0x646D)  // "dm", this developer's prefix

        let displayObject = displayFactory.init(descriptor: descriptorObject)

        let settingsObject = settingsClass.init()
        let settings = unsafeBitCast(settingsObject, to: SettingsWriting.self)
// The mode is the whole size (see hiDPI above); 60 Hz because a phone cannot show more. The starting mode comes first and is forced again below.
        let portraitMode = modeFactory.init(width: portraitWidth, height: portraitHeight, refreshRate: 60)
        let landscapeMode = modeFactory.init(width: portraitHeight, height: portraitWidth, refreshRate: 60)
        let smaller = (1...VirtualDisplayTextSizes.stepCount).flatMap { step in
            [portrait, landscape].map { full in
                let size = VirtualDisplayTextSizes.size(of: full, step: step)
                return modeFactory.init(width: UInt32(size.width), height: UInt32(size.height), refreshRate: 60)
            }
        }
        settings.put(modes: ((startLandscape ? [landscapeMode, portraitMode] : [portraitMode, landscapeMode]) + smaller) as NSArray)

        let proxy = unsafeBitCast(displayObject, to: DisplayReading.self)
        let applied = proxy.apply(settings: settingsObject)
// In a local because a property read in the log closure needs self. in an initialiser.
        let id = proxy.displayID()
        displayID = id
        guard applied, id != 0 else { throw Failure.refused(size) }

        self.display = displayObject
        self.isLandscape = startLandscape
        // Before the wait: the catalogue can be read during it, and an unnamed display is offered as "Display 13".
        Self.names.record(id, name: name, isPhoneManaged: isPhoneManaged)
    }

    /// Waits for the window server to take the display, which it does hundreds of milliseconds after it was made, then puts it in its mode and its place. Safe on one released meanwhile.
    @MainActor
    func settle() async {
        appearedInList = await Self.wait(timeout: .seconds(3)) { Self.activeDisplayIDs().contains(self.displayID) }
        guard display != nil else { return }
        guard appearedInList else {
            let listed = Self.activeDisplayIDs().map(String.init).joined(separator: ",")
            return virtualDisplayLog.notice("virtual display \(self.displayID, privacy: .public) was accepted by the window server; this process lists only \(listed, privacy: .public)")
        }
// Forced because this call is documented to select the current mode, and a later rotation uses the same route.
        await restoreCurrentMode()
        guard display != nil else { return }
// Placed explicitly: the window server puts the new panel below the built-in display, off the arrangement most people scroll to, which reads as never made. To the right of existing displays, top-aligned.
        Self.placeBesideExistingDisplays(displayID)
        let origin = CGDisplayBounds(displayID).origin
        let active = modeSize(landscape: isLandscape)
        virtualDisplayLog.notice("""
            virtual display \(self.displayID, privacy: .public) on screen at \
            \(Int(origin.x), privacy: .public),\(Int(origin.y), privacy: .public) · \
            \(Int(active.width), privacy: .public)×\(Int(active.height), privacy: .public) pixels
            """)
    }

    /// Dropping the reference is the whole teardown, and there is no second one to drop: what follows a release only watches the display leave.
    func release() {
        guard display != nil else { return }
        // Before the reference is dropped: once the display is gone a pointer on it sits at a coordinate no screen occupies. See bringPointerBack(from:).
        Self.bringPointerBack(from: CGDisplayBounds(displayID))
        display = nil
    }

    /// Whether the display left. A false is logged, not retried.
    @MainActor
    func remove() async -> Bool {
        release()
        return noteDeparture(await Self.wait(timeout: .seconds(3)) { self.hasLeft })
    }

    /// For a caller with no later to wait in, such as a quit. Returns at once for a display that has already gone.
    func removeNow() -> Bool {
        release()
        return noteDeparture(Self.waitTurningRunLoop(timeout: 3) { hasLeft })
    }

    private var hasLeft: Bool { !Self.activeDisplayIDs().contains(displayID) }

    private func noteDeparture(_ isGone: Bool) -> Bool {
        if isGone {
            Self.names.forget(displayID)
            virtualDisplayLog.notice("virtual display \(self.displayID, privacy: .public) removed")
        } else {
            virtualDisplayLog.error("virtual display \(self.displayID, privacy: .public) was released and is still on screen; the window server did not let go of it")
        }
        return isGone
    }

    /// Called from release(): a pointer left on the vanished display is one the user cannot find. CGWarpMouseCursorPosition, not a synthetic move, and the main display because it has the menu bar and so can never be one this app made.
    private static func bringPointerBack(from bounds: CGRect) {
        guard !bounds.isEmpty,
              let pointer = CGEvent(source: nil)?.location,
              bounds.contains(pointer)
        else { return }
        let main = CGDisplayBounds(CGMainDisplayID())
        guard !main.isEmpty else { return }
        CGWarpMouseCursorPosition(CGPoint(x: main.midX, y: main.midY))
        virtualDisplayLog.notice("pointer brought back from a virtual display")
    }

/// A second registered mode is not a second display. Recreating the display for a rotation would trip the identity trap: this Mac refuses a second display sharing vendor, product and serial.
/// Returns whether the window server accepted the switch; repeating the current orientation returns true without asking, so per-layout-pass reports do not reconfigure the display.
    @discardableResult
    func setOrientation(landscape: Bool) -> Bool {
        guard landscape != isLandscape else { return true }
        guard display != nil else { return false }
        guard Self.applyMode(displayID, size: modeSize(landscape: landscape)) else {
            return false
        }
        isLandscape = landscape
        virtualDisplayLog.notice("""
            virtual display \(self.displayID, privacy: .public) rotated to \
            \(landscape ? "landscape" : "portrait", privacy: .public)
            """)
        return true
    }

    /// Creating another CGVirtualDisplay can reset existing panels to 800x600 though their modes remain. Polls briefly because the display can appear before its mode list does, which otherwise makes this a silent no-op.
    @discardableResult @MainActor
    func restoreCurrentMode() async -> Bool {
        await Self.wait(timeout: .seconds(1)) {
            guard self.display != nil else { return true }
            return Self.applyMode(self.displayID, size: self.modeSize(landscape: self.isLandscape))
        }
    }

    // MARK: - The private classes

    private static let descriptorClass: NSObject.Type? = NSClassFromString("CGVirtualDisplayDescriptor") as? NSObject.Type
    private static let settingsClass: NSObject.Type? = NSClassFromString("CGVirtualDisplaySettings") as? NSObject.Type
    private static let displayClass: AnyClass? = NSClassFromString("CGVirtualDisplay")
    private static let modeClass: AnyClass? = NSClassFromString("CGVirtualDisplayMode")
}

/// Declared to match macOS 27, with unsigned int fields to match the class.
/// Reached by unsafeBitCast, not a cast: as? runs a conformance check a private class fails, so it would answer nil. Nothing checks signatures, so a renamed selector is a crash: a selector added to these protocols goes into ``VirtualDisplay/isAvailable`` too.
@objc private protocol DescriptorWriting: AnyObject {
    @objc(setQueue:) func put(queue: DispatchQueue)
    @objc(setName:) func put(name: NSString)
    @objc(setMaxPixelsWide:) func put(maxPixelsWide: UInt32)
    @objc(setMaxPixelsHigh:) func put(maxPixelsHigh: UInt32)
    @objc(setSizeInMillimeters:) func put(sizeInMillimeters: CGSize)
    @objc(setSerialNumber:) func put(serialNumber: UInt32)
    @objc(setProductID:) func put(productID: UInt32)
    @objc(setVendorID:) func put(vendorID: UInt32)
}

@objc private protocol SettingsWriting: AnyObject {
    @objc(setModes:) func put(modes: NSArray)
}

@objc private protocol DisplayReading: AnyObject {
    @objc(applySettings:) func apply(settings: AnyObject) -> Bool
    @objc(displayID) func displayID() -> UInt32
}

@objc private protocol DisplayCreating: AnyObject {
    @objc(initWithDescriptor:) init(descriptor: AnyObject)
}

@objc private protocol ModeCreating: AnyObject {
    @objc(initWithWidth:height:refreshRate:) init(width: UInt32, height: UInt32, refreshRate: Double)
}
