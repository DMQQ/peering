import CoreMedia
import PeeringKit
import RemoteCore
import SwiftUI
import UIKit

extension SessionModel {
    /// The speeds the joystick's double tap steps through, and back to the start.
    /// Halves for the first step: 1× is too slow for crossing a 5K display and the first thing anyone wants is a little more.
    static let pointerSpeeds: [Double] = [1, 1.5, 2, 2.5, 3]

    func cyclePointerSpeed() {
        Analytics.featureUsed(.pointerSpeedChanged)
        let speeds = Self.pointerSpeeds
        // `firstIndex` on the value, not a stored index: a speed not in the list (an older build's or hand-edited default) restarts the cycle instead of trapping.
        let index = speeds.firstIndex(of: pointerSpeed) ?? 0
        setPointerSpeed(speeds[(index + 1) % speeds.count])
    }

    func setPointerSpeed(_ speed: Double) {
        pointerSpeed = speed
        UserDefaults.standard.set(speed, forKey: PreferenceKeys.pointerSpeed)
    }

    var pointerSpeedLabel: String {
        pointerSpeed == pointerSpeed.rounded()
            ? "\(Int(pointerSpeed))"
            : String(format: "%.1f", pointerSpeed)
    }

    /// The only path input takes: everything goes through the session's coalescer, so the merge and never-drop rules live in one place.
    func send(_ command: RemoteCommand) {
        // Two rules: observe mode blocks all of `isUserInput`, while a mosaic only lacks a window for a point, so it blocks points and keystrokes but not Space switching. See `isBlockedByMosaic`.
        guard !isObserving || !command.isUserInput else { return }
        guard !isShowingMosaic || !command.isBlockedByMosaic else { return }
        if case .keyDown(let keyCode, _) = command, !ModifierHoldRule.isModifierKey(keyCode) { nonModifierKeyPresses += 1 }
        #if DEBUG
        SentCommandLog.shared.record(command)
        #endif
        switch command {
        case .switchSpace, .switchToSpace: viewResetRequests += 1
        default: break
        }
        session?.send(command)
    }

    func setObserveOnly(_ enabled: Bool) {
        Analytics.featureUsed(.observeOnlyChanged)
        guard enabled != isObserving else { return }
        if enabled { releaseLatchedModifiers() }
        isObserving = enabled
    }

    /// Every mode that stops the user's keys reaching the Mac must call this: the mode refuses the modifier's own key-up, so later typing would inherit Command or Shift.
    func releaseLatchedModifiers() {
        for release in latchedModifiers.releases { session?.send(release) }
        latchedModifiers = []
    }

    /// Every tap of a key goes through here, so a modifier the user latched is never left off one.
    func press(keyCode: UInt16, modifiers: Modifiers = []) {
        send(KeyTap(keyCode: keyCode, modifiers: modifiers, latched: latchedModifiers))
    }

    func send(_ tap: KeyTap) {
        for command in tap.commands { send(command) }
    }

    func setPrivacyMode(_ enabled: Bool) {
        Analytics.featureUsed(.privacyModeChanged)
        guard phase == .ready else { return }
        privacyModeEnabled = enabled
        send(.setPrivacyMode(enabled: enabled))
    }

    func lockMac() {
        Analytics.featureUsed(.macLocked)
        guard phase == .ready else { return }
        send(.lockScreen)
    }

    func selectSource(_ descriptor: CaptureSourceDescriptor) {
        // Through the source: a descriptor's id is its source's stable id, and the command must not be sent without recording the choice.
        selectSource(descriptor.source)
    }

    /// Shows the display with the Mac's lock screen and opens the keyboard for the password.
    /// The source it leaves is restored when the Mac reports the lock is gone.
    func showLockScreen(on displayID: UInt32) {
        Analytics.featureUsed(.lockScreenShown)
        guard let session = activeSession else { return }
        let current: CaptureSource? = activeSourceID?.hasPrefix("mosaic:") == true
            ? session.askedMosaicLayout.map { .mosaic($0) }
            : catalog?.all.first { $0.id == activeSourceID }?.source
        let lockScreen = CaptureSource.display(displayID)
        if let current, current.stableID != lockScreen.stableID {
            session.unlockDetour = (lockScreen, current)
        }
        selectSource(lockScreen)
        // The unlock sheet types the password itself; the keyboard opened under it and covered its field.
        showKeyboard = !isMacLocked
    }

    /// Recording the choice is the point: `activeSourceID` is what callers compare before switching, so a caller that sends `setCaptureSource` itself leaves a stale record and the next switch back reads as "already there".
    func selectSource(_ source: CaptureSource) {
        Analytics.featureUsed(.sourceSelected)
        // Read before the write below: it answers "was this end showing an arrangement a moment ago".
        let wasArrangement = activeSourceID?.hasPrefix("mosaic:") == true
        if ViewResetRule.sourceChangeResets(from: activeSourceID, to: source.stableID) { viewResetRequests += 1 }
        activeSourceID = source.stableID
        activeSession?.isAskingForMosaic = source.isMosaic
        // The ask as made is what the Mac builds; the arrangement computed later is not.
        if case .mosaic(let layout) = source {
            activeSession?.askedMosaicLayout = layout
            // The arrangement asked for is the one on screen if a config naming this exact mosaic arrived first (a reconnect where the Mac's cached description beat the catalogue), or this end was already showing one and asks for the same again: the Mac answers an ask it is already capturing with no config. The canvas settles the second case. See `CGSize/matches(_:)`.
            if activeSession?.picture?.sourceID == source.stableID
                || (wasArrangement && activeSession?.picture?.pixelSize.matchesCanvas(layout.canvas) == true) {
                activeSession?.pictureMosaicLayout = layout
            }
        } else {
            activeSession?.askedMosaicLayout = nil
        }

        // The one place the user's choice is saved; a session's own default never comes through here. A mosaic has its own store, and leaving the single source untouched gives it a fallback.
        if !source.isMosaic, let hostID = currentHostID {
            ChosenSourceStore.save(source, hostID: hostID)
        }

        // A remembered arrangement lasts as long as the user is inside it: selecting one of its tiles keeps it, selecting anything else leaves it behind.
        if !source.isMosaic,
           !mosaicChoices.contains(where: { $0.source == source }) {
            mosaicChoices = []
        }

        session?.selectCaptureSource(source)
    }

    func launchApplication(_ descriptor: InstalledApplicationDescriptor) {
        Analytics.featureUsed(.applicationLaunched)
        send(.launchApplication(bundleIdentifier: descriptor.bundleIdentifier))
    }

    func setKeyboardMode(_ mode: KeyboardMode) {
        Analytics.featureUsed(.keyboardModeChanged)
        keyboardMode = mode
        UserDefaults.standard.set(mode.rawValue, forKey: PreferenceKeys.keyboardMode)
    }

    /// Sent as a real modifier key press, not flag bits: `flags` describes one event and does not release the modifier, so the window server would think it held.
    func toggleModifier(_ bit: Modifiers, keyCode: UInt16) {
        let isOn = latchedModifiers.contains(bit)
        if isOn {
            latchedModifiers.remove(bit)
            send(.keyUp(keyCode: keyCode, modifiers: []))
        } else {
            latchedModifiers.insert(bit)
            send(.keyDown(keyCode: keyCode, modifiers: []))
        }
    }

    func pressReturn() {
        noteCommitted(typedDraft)
        typedPreview = ""
        press(keyCode: MacKeyCode.returnKey)
        // The keyboard goes with the line: the bar and its field exist only while it is up, so this empties the field from every door into a commit.
        showKeyboard = false
    }

    private func noteCommitted(_ line: String) {
        let sent = line.trimmingCharacters(in: .whitespacesAndNewlines)
        committedFieldText = sent.isEmpty ? nil : sent
        typedDraft = ""
        pendingField = nil
    }

    func handleTypedText(_ text: String) {
        guard !text.isEmpty else { return }
        // A newline is a Return delivered as text, so it commits the line.
        if text.contains(where: \.isNewline) { noteCommitted(typedDraft) }
        // Bounded far beyond anything the bar draws; it only stops unbounded growth.
        typedPreview = text.contains(where: \.isNewline)
            ? ""
            : String((typedPreview + text).suffix(400))

        if !ComboKeys.typesAsKeystroke(keycodeMode: keyboardMode == .keycode, anyModifierLatched: !latchedModifiers.isEmpty) {
            send(.textInput(text))
        } else {
            // Per character with latched modifiers attached; a character with no Mac keycode (emoji, CJK) falls back to text injection.
            for character in text {
                guard let code = KeycodeMap.macOSKeycode(forCharacter: character) else {
                    send(.textInput(String(character)))
                    continue
                }
                // Shifted characters share their unshifted key, so shift rides along or "Hello" arrives as "hello".
                press(keyCode: code, modifiers: KeycodeMap.characterNeedsShift(character) ? .shift : [])
            }
        }
    }

    func handleBackspace() {
        typedPreview = String(typedPreview.dropLast())
        // Sent in both modes, since Unicode mode has no text to delete over.
        press(keyCode: MacKeyCode.delete)
    }

    func handleHardwareKey(_ usage: UIKeyboardHIDUsage, down: Bool, flags: UIKeyModifierFlags) {
        guard keyboardMode == .keycode,
              let code = KeycodeMap.macOSKeycode(for: usage)
        else { return }
        // The latch rides along: a modifier held on the Mac must be in the flags of every event sent meanwhile.
        let modifiers = KeycodeMap.modifiers(from: flags).union(latchedModifiers)
        send(down ? .keyDown(keyCode: code, modifiers: modifiers)
                  : .keyUp(keyCode: code, modifiers: modifiers))
    }

    // MARK: - Geometry

    var isAutomaticQuality: Bool {
        activeSession?.isAutomaticQuality ?? (streamQuality == .auto)
    }

    var videoCeiling: AutoQualityPolicy.Tier {
        activeSession?.videoCeiling ?? .ultra
    }

    /// The Settings tab is unreachable mid-session, so the no-session branch is the case it exists for: it writes the choice down and the next session reads it back.
    func setAutomaticQuality(_ automatic: Bool) {
        Analytics.featureUsed(.autoQualityChanged)
        guard let activeSession else {
            rememberQualityChoice(automatic ? .auto : (lastManualQuality ?? streamQuality))
            return
        }
        activeSession.setAutomaticQuality(automatic)
    }

    /// Saving makes the Settings row and this one the same setting. Written even with no session.
    func setStreamQuality(_ quality: StreamQuality) {
        Analytics.featureUsed(.qualityChanged)
        guard let activeSession else {
            // No Mac to tell and nothing to gate: with no session no relay carries the bytes.
            rememberQualityChoice(quality)
            return
        }
        activeSession.setStreamQuality(quality)
    }
}
