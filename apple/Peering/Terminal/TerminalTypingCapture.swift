import PeeringKit
import SwiftUI
import UIKit

/// The screen session's hidden field, set up for a shell: every edit goes straight down the wire, uncorrected.
struct TerminalTypingCapture: UIViewRepresentable {
    @Binding var isTyping: Bool
    let type: (String) -> Void
    let delete: (Int) -> Void
    let enter: () -> Void
    /// The bytes of a hardware key that is not plain text.
    let key: (String) -> Void

    func makeUIView(context: Context) -> KeyboardTypingView {
        let view = KeyboardTypingView()
        view.smartQuotesType = .no
        view.smartDashesType = .no
        view.smartInsertDeleteType = .no
        view.spellCheckingType = .no
        return view
    }

    func updateUIView(_ view: KeyboardTypingView, context: Context) {
        view.autocorrectionType = .no
        view.returnKeyType = .default
        view.onType = type
        view.onDelete = delete
        view.onReturn = enter
        view.onHardwareKey = { pressed in
            let flags = pressed.modifierFlags
            guard !flags.contains(.command),
                let bytes = TerminalKeyInput.bytes(
                    usage: pressed.keyCode.rawValue, characters: pressed.charactersIgnoringModifiers,
                    control: flags.contains(.control), alternate: flags.contains(.alternate))
            else { return }
            if bytes == "\r" {
                enter()
            } else if bytes == "\u{7F}" {
                delete(1)
            } else if !flags.contains(.control), !flags.contains(.alternate), !bytes.hasPrefix("\u{1B}"), bytes != "\t" {
                type(pressed.characters)
            } else {
                key(bytes)
            }
        }
        view.onEndEditing = { DispatchQueue.main.async { isTyping = false } }
        if isTyping, !view.isFirstResponder {
            // With no window yet `becomeFirstResponder` is a silent no-op.
            DispatchQueue.main.async { view.becomeFirstResponder() }
        } else if !isTyping, view.isFirstResponder {
            view.resignFirstResponder()
        }
    }
}
