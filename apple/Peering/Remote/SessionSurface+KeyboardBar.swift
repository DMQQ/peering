import PeeringKit
import RemoteCore
import SwiftUI
import UIKit

extension SessionSurface {
    /// One row: the iPhone keyboard types into a hidden field, and the strip sends the keys it lacks. With the keyboard up the dock and rails are behind it, so this row is all there is to press.
    var keyboardInputBar: some View {
        ZStack {
            HStack(spacing: 8) {
                compactCapButton(icon: "keyboard.chevron.compact.down", large: true) { model.showKeyboard = false }
                    .accessibilityLabel("Hide keyboard")
                dictationButton
                KeyStrip(mode: keyStripMode) { code, modifiers in sendKey(keyCode: code, modifiers: modifiers) }
                    .frame(maxWidth: .infinity)
                compactCapButton(icon: keyStripMode.next.symbol, large: true) {
                    withAnimation(Motion.settle) { keyStripMode = keyStripMode.next }
                }
                .accessibilityLabel(keyStripMode.next.name)
                RepeatingDeleteKey(large: true) { model.handleBackspace() }
                compactCapButton(icon: "return", filled: true, large: true) { model.pressReturn() }
                    .accessibilityLabel("Enter")
            }
            .opacity(dictation.isActive ? 0 : 1)
            .allowsHitTesting(!dictation.isActive)
            dictationOverlay
        }
        .background(alignment: .leading) { hiddenTypingField }
        .animation(Motion.settle, value: dictation.state)
        .padding(.horizontal, 10)
        .padding(.vertical, deviceIsLandscape ? 8 : 10)
        .glassSurface(in: RoundedRectangle(cornerRadius: ChromeMetrics.cornerRadius, style: .continuous))
        .padding(.horizontal, ChromeMetrics.edgeInset)
        .padding(.top, deviceIsLandscape ? 4 : ChromeMetrics.edgeInset)
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { keyboardBarTop = $0 }
    }

    @ViewBuilder
    private var dictationOverlay: some View {
        switch dictation.state {
        case .listening, .finishing, .stopped:
            DictationOverlay(dictation: dictation, finish: { dictation.finish() }, cancel: { dictation.cancel() })
        case .denied, .unavailable:
            DictationNotice(denied: dictation.state == .denied) { dictation.dismissMessage() }
        case .idle:
            EmptyView()
        }
    }

    private var dictationButton: some View {
        Button {
            dictation.start { [model] spoken in model.insertDictation(spoken) }
        } label: {
            Image(systemName: "mic.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .glassSurface(in: Circle(), interactive: true)
                .contentShape(Circle())
        }
        .buttonStyle(RailButtonStyle(scale: 0.9, haptic: true))
        .accessibilityLabel(String(localized: "Dictate", table: "Dictation"))
    }

    /// Kept in the hierarchy so it can hold the iPhone keyboard's focus and receive its edits, but not drawn: the strip takes the room a text field had.
    private var hiddenTypingField: some View {
        KeyboardTypingCapture(
            model: model,
            isLarge: false,
            isFocused: Binding(
                get: { model.showKeyboard },
                set: { model.showKeyboard = $0 }
            )
        )
        .frame(width: 2, height: 2)
        .opacity(0.02)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
