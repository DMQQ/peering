import Foundation
import PeeringKit
import Observation
import RemoteCore
import SwiftUI
import UIKit
import WidgetKit
import os

extension SessionModel {
    /// The keyboard goes with the window: whatever field it was typing into is closing, and a manually opened keyboard gets no blur to follow.
    /// A window shown on its own is left for the main display at once: the Mac's last frame of it otherwise stayed on screen as if it were still open.
    func closeWindow(_ windowID: UInt32) {
        showKeyboard = false
        send(.performWindowAction(windowID: windowID, action: .close))
        if activeSourceID == CaptureSource.window(windowID).stableID, let display = catalog?.displays.first?.source {
            selectSource(display)
        }
    }

    func textFocusChanged(_ focus: TextFocus) {
        let enabled = UserDefaults.standard.object(forKey: PreferenceKeys.opensKeyboardForTextFields) as? Bool ?? true
        typedDraft = ""
        pendingField = nil
        fieldCaret = nil
        guard enabled, !isObserving, !isShowingMosaic, !isPanelOpen, !isMacLocked, !connectingCover.isShown else { return }
        // Only the screen view has the floating keyboard; in the trackpad or the workspace it opened over a view with its own typing field.
        if let session = activeSession, session.modeResolved, session.mode != .screen { return }
        if focus.isEditable {
            guard !showKeyboard else { return }
            showKeyboard = true
            keyboardOpenedByFocus = true
        } else if keyboardOpenedByFocus {
            showKeyboard = false
        }
    }

    func fieldStateChanged(_ state: FieldState) {
        fieldCaret = state.caret
        guard state.text != nil else { return }
        pendingField = state
        applyPendingFieldWhenQuiet()
    }

    private func applyPendingFieldWhenQuiet() {
        guard let state = pendingField, let text = state.text else { return }
        let wait = Self.fieldSettleTime - (lastLocalEdit?.elapsedSeconds() ?? Self.fieldSettleTime)
        if wait > 0 {
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(wait))
                self?.applyPendingFieldWhenQuiet()
            }
            return
        }
        pendingField = nil
        if let committed = committedFieldText {
            if text.contains(committed) { return }
            committedFieldText = nil
        }
        typedDraft = text
        let selection = state.selection(inTextOfLength: (text as NSString).length)
        draftSelection = NSRange(location: selection.location, length: selection.length)
        fieldSerial += 1
    }

    static let fieldSettleTime: TimeInterval = 0.8
}
