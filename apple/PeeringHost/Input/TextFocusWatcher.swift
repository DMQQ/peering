import AppKit
import ApplicationServices
import Foundation
import PeeringKit
import RemoteCore
import os

private let focusLog = Logger(subsystem: "pl.dmq.peering.host", category: "focus")

/// Reports each move of the Mac's keyboard focus, and whether it landed somewhere that takes typing.
///
/// The app with the keyboard is listened to, and what it announces is read at once. Where the focus is, is asked ten times a second all the same, one question each time: a process can take the keyboard without becoming the active app (Spotlight, the Touch ID dialog), and nobody listens to it before it has. How often the field itself is read is ``FieldReadPace``'s to say.
///
/// `@unchecked Sendable`: every mutable property is touched only on `queue`.
nonisolated final class TextFocusWatcher: @unchecked Sendable {
    /// What the phone is looking at. Another picture moves the caret in it, and can take the focus out of it.
    private struct Picture: Equatable {
        var transform: InputTransform?
        var viewedProcess: pid_t?
    }

    private var onChange: (@Sendable (TextFocus) -> Void)?
    private var onField: (@Sendable (FieldState) -> Void)?
    private var transform: (@Sendable () -> InputTransform?)?
    private var viewedProcess: (@Sendable () -> pid_t?)?
    private var picture = Picture()
    private let queue = DispatchQueue(label: "pl.dmq.peering.host.text-focus", qos: .utility)
    private let systemWide = AXUIElementCreateSystemWide()
    private var timer: DispatchSourceTimer?
    private var isBeatPulledIn = false
    private var activations: (any NSObjectProtocol)?
    private var announcements: FieldAnnouncements?
    private var trees = ExposedTrees()
    private var pace = FieldReadPace()
    private var reader = FieldStateReader()
    private var lastElement: AXUIElement?
    private var lastField: FieldState?
    /// `lastElement` is a new one that nobody listens to yet.
    private var isFieldUnfollowed = false
    /// Set on start, so where focus already is when a phone connects is recorded rather than sent:
    /// only a move the user makes should open the phone's keyboard.
    private var needsBaseline = true
    private var typedReadPending = false

    init() {
        Accessibility.limitEveryCall()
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
            pace.stirred(at: .now)
            guard timer == nil else { return pullInBeat() }
            needsBaseline = true
            if let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier { trees.expose(pid) }
            watchActivations()
            if announcements == nil { announcements = makeAnnouncements() }
            let timer = DispatchSource.makeTimerSource(queue: queue)
            timer.setEventHandler { [weak self] in self?.beat() }
            self.timer = timer
            scheduleBeats(after: .zero)
            timer.resume()
        }
    }

    /// Takes back what was turned on in other apps too.
    func stop() {
        queue.async { [self] in
            timer?.cancel()
            timer = nil
            if let activations { NSWorkspace.shared.notificationCenter.removeObserver(activations) }
            activations = nil
            announcements?.stop()
            trees.giveBackAll()
            pace = FieldReadPace()
            reader.forgetCaret()
            lastElement = nil
            lastField = nil
        }
    }

    /// For a quit, whose process is gone before a stop on `queue` would have run. Bounded, since a hung app may be the one being asked.
    func finishStopping(within limit: DispatchTimeInterval) {
        let finished = DispatchSemaphore(value: 0)
        queue.async { finished.signal() }
        _ = finished.wait(timeout: .now() + limit)
    }

    func clicked(at location: CGPoint) {
        // Only the element under the finger: focus moves a beat later, and asked this early it can still name the field being left.
        queue.asyncAfter(deadline: .now() + .milliseconds(30)) { [self] in
            guard timer != nil, AXIsProcessTrusted(), !OwnWindows.contains(location), !OwnWindows.isFrontmost else { return }
            guard element(at: location)?.isEditable == true else { return }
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
                if let lastElement { readField(lastElement) }
                followField()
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

    /// A key from the phone moves the caret: it is read again at once rather than at the next beat, so the picture keeps up with the typing.
    func typed() {
        queue.async { [self] in
            guard timer != nil, !typedReadPending else { return }
            typedReadPending = true
            pace.stirred(at: .now)
            queue.asyncAfter(deadline: .now() + .milliseconds(60)) { [self] in
                typedReadPending = false
                if let lastElement { readField(lastElement) }
            }
        }
    }

    // MARK: - Beats and announcements

    private func scheduleBeats(after delay: Duration) {
        timer?.schedule(
            deadline: .now() + .nanoseconds(Int(delay / .nanoseconds(1))),
            repeating: .nanoseconds(Int(FieldReadPace.beat / .nanoseconds(1))),
            leeway: .milliseconds(20)
        )
    }

    private func pullInBeat() {
        guard !isBeatPulledIn else { return }
        isBeatPulledIn = true
        scheduleBeats(after: pace.delay(afterAnnouncementAt: .now))
    }

    private func makeAnnouncements() -> FieldAnnouncements {
        FieldAnnouncements { [weak self] announcement in
            let time = ContinuousClock.now
            guard let self else { return }
            queue.async { [self] in announced(announcement, at: time) }
        }
    }

    private func announced(_ announcement: FieldReadPace.Announcement, at time: ContinuousClock.Instant) {
        guard timer != nil else { return }
        pace.announced(announcement, at: time)
        pullInBeat()
    }

    /// An app is asked for its fields as it comes to the front, so its tree is being built before the first tap in it.
    private func watchActivations() {
        activations = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: nil
        ) { @Sendable [weak self] notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard let self, let pid = app?.processIdentifier else { return }
            queue.async { [self] in
                guard timer != nil, AXIsProcessTrusted() else { return }
                trees.expose(pid)
                announced(.focus, at: .now)
            }
        }
    }

    private func beat() {
        isBeatPulledIn = false
        let frontmost = NSWorkspace.shared.frontmostApplication?.processIdentifier
        guard AXIsProcessTrusted(), frontmost != getpid() else { return }
        let seen = Picture(transform: transform?(), viewedProcess: viewedProcess?())
        if seen != picture { pace.stirred(at: .now) }
        picture = seen
        pace.stirred(at: .now - Self.timeSinceInput())
        look()
        if lastElement == nil, let frontmost { announcements?.follow(process: frontmost) }
        followField()
        trees.tend(using: [frontmost, seen.viewedProcess, lastElement?.processID].compactMap(\.self))
    }

    /// By a hand on the Mac or by the phone: scrolling and dragging move a caret that no app announces.
    private static func timeSinceInput() -> Duration {
        let kinds: [CGEventType] = [.scrollWheel, .keyDown, .leftMouseDown, .leftMouseDragged]
        let seconds = kinds.map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }.min()
        return .seconds(min(seconds ?? 0, 3600))
    }

    // MARK: - Focus

    private func look() {
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(systemWide, kAXFocusedUIElementAttribute as CFString, &value)
        // An app too busy to answer has not lost focus: taken as none, it closed the phone's keyboard mid-sentence.
        if result == .cannotComplete { return }
        let element = result == .success ? value.map { $0 as! AXUIElement }.flatMap(inViewedApp) : nil

        if needsBaseline {
            needsBaseline = false
            if let element { adopt(element) }
            return
        }
        guard let element else {
            guard lastElement != nil else { return }
            lastElement = nil
            lastField = nil
            reader.forgetCaret()
            announcements?.stop()
            onChange?(TextFocus(isEditable: false))
            return
        }
        if let lastElement, CFEqual(element, lastElement) {
            if pace.shouldRead(at: .now) { readField(element) }
        } else {
            focusMoved(to: element)
        }
    }

    private func focusMoved(to element: AXUIElement) {
        if let pid = element.processID { trees.expose(pid) }
        // Chrome often does not answer while it builds its tree. Recorded now, the field would count as not editable for as long as it kept focus; asked again at the next beat, it opens the keyboard a moment late instead.
        guard let editable = element.editability else { return }
        adopt(element)
        focusLog.debug("focus moved · \(element.attribute(kAXRoleAttribute) as? String ?? "no role", privacy: .public) · editable \(editable)")
        onChange?(TextFocus(isEditable: editable))
        if editable { readField(element) }
    }

    /// Records `element` as where focus is, its field read afresh when it is a new one.
    private func adopt(_ element: AXUIElement) {
        if let lastElement, CFEqual(lastElement, element) { return }
        lastElement = element
        lastField = nil
        reader.forgetCaret()
        isFieldUnfollowed = true
    }

    /// After the phone was told, which must not wait for the app to take the observer.
    private func followField() {
        guard isFieldUnfollowed, let lastElement, let pid = lastElement.processID else { return }
        isFieldUnfollowed = false
        let isObserved = announcements?.follow(field: lastElement, of: pid) ?? false
        pace.watch(process: pid, isObserved: isObserved, at: .now)
    }

    /// Focus in another app than the one the phone shows counts as no focus: the caret there is not in the picture, and the keyboard would open for typing that lands elsewhere.
    private func inViewedApp(_ element: AXUIElement) -> AXUIElement? {
        guard let pid = element.processID else { return element }
        return ViewedProcess.admits(focusedProcess: pid, viewed: picture.viewedProcess) ? element : nil
    }

    private func readField(_ element: AXUIElement) {
        guard onField != nil, element.isEditable else { return }
        let started = ContinuousClock.now
        let state = reader.read(element, by: transform?())
        pace.didRead(startedAt: started, found: FieldReadPace.change(from: lastField, to: state))
        guard state != lastField else { return }
        lastField = state
        onField?(state)
    }

    private func element(at location: CGPoint) -> AXUIElement? {
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(systemWide, Float(location.x), Float(location.y), &hit) == .success else { return nil }
        return hit
    }

    /// A tap that lands in a Chromium app whose tree was never asked for finds only its web area,
    /// so the tree is exposed first and the focused element counts as well as the one under the finger.
    /// The focused element is recorded only when it takes typing: Chrome moves focus a beat after the click,
    /// and recording the element it was leaving hid the move from the poll, so the phone's keyboard never opened.
    private func editableElement(at location: CGPoint) -> Bool {
        if let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier { trees.expose(pid) }
        if let focused = systemWide.attribute(kAXFocusedUIElementAttribute).map({ $0 as! AXUIElement }), focused.editability == true {
            adopt(focused)
            return true
        }
        return element(at: location)?.isEditable == true
    }
}
