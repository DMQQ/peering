import ApplicationServices
import AppKit
import Foundation
import PeeringKit
import RemoteCore
import os

private let focusLog = Logger(subsystem: "pl.dmq.peering.host", category: "focus")

/// Reports each move of the Mac's keyboard focus, and whether it landed somewhere that takes typing.
nonisolated final class TextFocusWatcher: @unchecked Sendable {
    private var onChange: (@Sendable (TextFocus) -> Void)?
    private var onField: (@Sendable (FieldState) -> Void)?
    private var transform: (@Sendable () -> InputTransform?)?
    private var viewedProcess: (@Sendable () -> pid_t?)?
    private var lastField: FieldState?
    /// Past this a field is a document, and sending it whole every time it changes is the wrong trade.
    private static let longestReadableText = 8000
    private let queue = DispatchQueue(label: "pl.dmq.peering.host.text-focus", qos: .utility)
    private let systemWide = AXUIElementCreateSystemWide()
    private var timer: DispatchSourceTimer?
    private var lastElement: AXUIElement?
    /// Set on start, so where focus already is when a phone connects is recorded rather than sent:
    /// only a move the user makes should open the phone's keyboard.
    private var needsBaseline = true
    private var exposed: Set<pid_t> = []
    /// The last caret whose bounds the field answered with, cleared when focus moves.
    private var lastExactCaret: NormalizedPoint?
    private var typedReadPending = false

    init() {
        // A hung application would otherwise hold each poll for the system's default of 6 seconds.
        AXUIElementSetMessagingTimeout(systemWide, 0.25)
    }

    func start(
        transform: @escaping @Sendable () -> InputTransform?,
        viewedProcess: @escaping @Sendable () -> pid_t?,
        onChange: @escaping @Sendable (TextFocus) -> Void,
        onField: @escaping @Sendable (FieldState) -> Void
    ) {
        queue.async { [self] in
            self.onChange = onChange
            self.onField = onField
            self.transform = transform
            self.viewedProcess = viewedProcess
            lastField = nil
            guard timer == nil else { return }
            needsBaseline = true
            if let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier { exposeTree(of: pid) }
            let timer = DispatchSource.makeTimerSource(queue: queue)
            // Ten reads a second: the phone's picture glides after the caret, and at three it trailed the typing in visible steps.
            timer.schedule(deadline: .now(), repeating: .milliseconds(100), leeway: .milliseconds(20))
            timer.setEventHandler { [weak self] in self?.poll() }
            timer.resume()
            self.timer = timer
        }
    }

    func clicked(at location: CGPoint) {
        // Only the element under the finger: focus moves a beat later, and asked this early it can still name the field being left.
        queue.asyncAfter(deadline: .now() + .milliseconds(30)) { [self] in
            guard timer != nil, AXIsProcessTrusted(), !OwnWindows.contains(location), !OwnWindows.isFrontmost else { return }
            var hit: AXUIElement?
            guard AXUIElementCopyElementAtPosition(systemWide, Float(location.x), Float(location.y), &hit) == .success,
                  hit.map(Self.isEditable) == true else { return }
            onChange?(TextFocus(isEditable: true))
        }
        queue.asyncAfter(deadline: .now() + .milliseconds(150)) { [self] in
            guard timer != nil, AXIsProcessTrusted() else { return }
            let editable = OwnWindows.contains(location) || OwnWindows.isFrontmost ? false : editableElement(at: location)
            focusLog.debug("click · editable \(editable)")
            if editable {
                onChange?(TextFocus(isEditable: true))
                // The field goes after the focus even when unchanged: the phone drops its caret on every focus message, and when a poll had already
                // reported the new field this click left the phone with none, so tapping an empty field did not bring the picture to it.
                lastField = nil
                if let lastElement { pollField(lastElement) }
                return
            }
            // Editors that draw their own text (Zed) expose no text role, but the system cursor still turns into an I-beam over them.
            let onChange = onChange
            DispatchQueue.main.async {
                let overText = NSCursor.currentSystem == NSCursor.iBeam
                focusLog.debug("click · I-beam \(overText)")
                onChange?(TextFocus(isEditable: overText))
            }
        }
    }

    /// A tap that lands in a Chromium app whose tree was never asked for finds only its web area,
    /// so the tree is exposed first and the focused element counts as well as the one under the finger.
    /// The focused element is recorded only when it takes typing: Chrome moves focus a beat after the click,
    /// and recording the element it was leaving hid the move from the poll, so the phone's keyboard never opened.
    private func editableElement(at location: CGPoint) -> Bool {
        if let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier { exposeTree(of: pid) }
        var focused: CFTypeRef?
        if AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
           let element = focused.map({ $0 as! AXUIElement }), Self.editability(of: element) == true {
            adopt(element)
            return true
        }
        var hit: AXUIElement?
        let found = AXUIElementCopyElementAtPosition(systemWide, Float(location.x), Float(location.y), &hit)
        return found == .success && hit.map(Self.isEditable) == true
    }

    /// A key from the phone moves the caret: it is read again at once rather than at the next poll, so the picture keeps up with the typing.
    func typed() {
        queue.async { [self] in
            guard timer != nil, !typedReadPending else { return }
            typedReadPending = true
            queue.asyncAfter(deadline: .now() + .milliseconds(60)) { [self] in
                typedReadPending = false
                if let lastElement { pollField(lastElement) }
            }
        }
    }

    /// Records `element` as where focus is, its field read afresh when it is a new one.
    private func adopt(_ element: AXUIElement) {
        if let lastElement, CFEqual(lastElement, element) { return }
        lastElement = element
        lastField = nil
        lastExactCaret = nil
    }

    func stop() {
        queue.async { [self] in
            timer?.cancel()
            timer = nil
            lastElement = nil
            lastField = nil
        }
    }

    private func poll() {
        guard AXIsProcessTrusted(), !OwnWindows.isFrontmost else { return }
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(
            systemWide,
            kAXFocusedUIElementAttribute as CFString,
            &value
        )
        // An app too busy to answer has not lost focus: taken as none, it closed the phone's keyboard mid-sentence.
        if result == .cannotComplete { return }
        let element = result == .success ? value.map { $0 as! AXUIElement }.flatMap(inViewedApp) : nil

        if needsBaseline {
            needsBaseline = false
            lastElement = element
            return
        }
        switch (element, lastElement) {
        case (nil, nil): return
        case let (element?, last?) where CFEqual(element, last):
            pollField(element)
            return
        default: break
        }

        guard let element else {
            lastElement = nil
            lastField = nil
            lastExactCaret = nil
            onChange?(TextFocus(isEditable: false))
            return
        }
        var pid: pid_t = 0
        if AXUIElementGetPid(element, &pid) == .success { exposeTree(of: pid) }
        // Chrome often does not answer while it builds its tree. Recorded now, the field would count as not editable for as long as it kept focus; asked again at the next poll, it opens the keyboard a moment late instead.
        guard let editable = Self.editability(of: element) else { return }
        adopt(element)
        var role: CFTypeRef?
        AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role)
        focusLog.debug("focus moved · \(role as? String ?? "no role", privacy: .public) · editable \(editable)")
        onChange?(TextFocus(isEditable: editable))
        if editable { pollField(element) }
    }

    /// Focus in another app than the one the phone shows counts as no focus: the caret there is not in the picture, and the keyboard would open for typing that lands elsewhere.
    private func inViewedApp(_ element: AXUIElement) -> AXUIElement? {
        var pid: pid_t = 0
        guard AXUIElementGetPid(element, &pid) == .success else { return element }
        return ViewedProcess.admits(focusedProcess: pid, viewed: viewedProcess?()) ? element : nil
    }

    private func pollField(_ element: AXUIElement) {
        guard onField != nil, Self.isEditable(element) else { return }
        AXUIElementSetMessagingTimeout(element, 0.25)

        var subrole: CFTypeRef?
        AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subrole)
        let isSecure = (subrole as? String) == "AXSecureTextField"

        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        // A terminal's one text area is its whole screen, so mirroring it fills the phone's field with the program's output.
        let isTerminal = NSRunningApplication(processIdentifier: pid)
            .flatMap(\.bundleIdentifier)
            .map(watchedBundleIDs.contains) ?? false

        var text: String?
        // Asked first: copying a long document ten times a second only to drop it costs both apps.
        var countValue: CFTypeRef?
        let isTooLong = AXUIElementCopyAttributeValue(element, kAXNumberOfCharactersAttribute as CFString, &countValue) == .success
            && (countValue as? Int ?? 0) > Self.longestReadableText
        if !isSecure, !isTerminal, !isTooLong {
            var value: CFTypeRef?
            if AXUIElementCopyAttributeValue(element, kAXValueAttribute as CFString, &value) == .success,
               let string = value as? String,
               string.utf16.count <= Self.longestReadableText {
                text = string
            }
        }

        var selection = CFRange(location: 0, length: 0)
        var rangeValue: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &rangeValue) == .success,
           let rangeValue, CFGetTypeID(rangeValue) == AXValueGetTypeID() {
            AXValueGetValue(rangeValue as! AXValue, .cfRange, &selection)
        } else if let text {
            selection = CFRange(location: text.utf16.count, length: 0)
        }

        let state = FieldState(
            text: text,
            selectionLocation: selection.location,
            selectionLength: selection.length,
            caret: isSecure ? nil : caret(of: element, selection: selection, text: text)
        )
        guard state != lastField else { return }
        lastField = state
        onField?(state)
    }

    /// The insertion point, halfway down its line, in the picture's normalized space. See ``CaretProbe/keepsLastCaret(for:)`` for a read that misses.
    private func caret(of element: AXUIElement, selection: CFRange, text: String?) -> NormalizedPoint? {
        guard let transform = transform?() else { return nil }
        if let measured = Self.measuredCaret(of: element, selection: selection, text: text, by: transform) {
            lastExactCaret = measured
            return measured
        }
        if CaretProbe.keepsLastCaret(for: text), let lastExactCaret {
            focusLog.debug("caret · bounds missed, kept the last")
            return lastExactCaret
        }
        return Self.frameRect(of: element).flatMap { Self.normalized(CaretProbe.start(of: $0), by: transform) }
    }

    /// Chromium and Electron apps build their accessibility tree only for assistive software, so
    /// their text fields are invisible here until asked. Electron honours `AXManualAccessibility`,
    /// but Chrome answers it with "attribute unsupported" and exposes a page's fields only to
    /// `AXEnhancedUserInterface`, which is kept to browsers because it slows window animations elsewhere.
    private func exposeTree(of pid: pid_t) {
        guard exposed.insert(pid).inserted else { return }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        let bundle = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? ""
        if Self.chromiumBrowsers.contains(bundle) {
            AXUIElementSetAttributeValue(app, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
        }
    }

    private static let chromiumBrowsers: Set<String> = [
        "com.google.Chrome", "com.google.Chrome.beta", "com.google.Chrome.canary",
        "com.brave.Browser", "com.microsoft.edgemac", "company.thebrowser.Browser",
        "com.vivaldi.Vivaldi", "com.operasoftware.Opera", "org.chromium.Chromium",
    ]

    static func isEditable(_ element: AXUIElement) -> Bool {
        editability(of: element) ?? false
    }

    /// Whether the element takes typing, or nil when its app did not answer in time.
    private static func editability(of element: AXUIElement) -> Bool? {
        var role: CFTypeRef?
        let roleResult = AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role)
        if roleResult == .cannotComplete { return nil }
        if roleResult == .success, let role = role as? String,
           [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole].contains(role) {
            return true
        }
        var ancestor: CFTypeRef?
        let ancestorResult = AXUIElementCopyAttributeValue(element, "AXEditableAncestor" as CFString, &ancestor)
        if ancestorResult == .cannotComplete { return nil }
        return ancestorResult == .success && ancestor != nil
    }
}
