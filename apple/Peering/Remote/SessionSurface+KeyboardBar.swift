import PeeringKit
import RemoteCore
import SwiftUI
import UIKit

extension SessionSurface {
    /// One scrolling row: the iPhone keyboard types, deletes and returns through a hidden field, and the row sends the keys it lacks. With the keyboard up the dock and rails are behind it, so this row is all there is to press.
    var keyboardInputBar: some View {
        ZStack {
            HStack(spacing: 0) {
                // The way out and Return stay put, outside the strip that scrolls; the scroll view clips, so no key slides under them.
                hideKeyboardKey.padding(.leading, 10)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        StripKey(label: .symbol("mic.fill"), name: String(localized: "Dictate", table: "Dictation")) {
                            dictation.start { [model] spoken, _ in model.insertDictation(spoken) }
                        }
                        StripKey(label: .symbol(keyStripMode.next.symbol), name: keyStripMode.next.name) {
                            withAnimation(Motion.settle) { keyStripMode = keyStripMode.next }
                        }
                        Divider().frame(height: 24).overlay(Color.white.opacity(0.2))
                        KeyStrip(mode: keyStripMode, arrowPad: keyboardArrowPad) { code, modifiers in sendKey(keyCode: code, modifiers: modifiers) }
                    }
                    .padding(.horizontal, 10)
                }
                returnKey.padding(.trailing, 10)
            }
            .opacity(dictation.isActive ? 0 : 1)
            .allowsHitTesting(!dictation.isActive)
            dictationOverlay
        }
        .animation(Motion.settle, value: dictation.state)
        .padding(.vertical, deviceIsLandscape ? 8 : 10)
        .glassSurface(in: RoundedRectangle(cornerRadius: ChromeMetrics.keyboardBarRadius, style: .continuous))
        .arrowPad(keyboardArrowPad, side: .above(lift: ArrowPadPlace.stripLift)) { sendKey(keyCode: $0.macKeyCode) }
        .padding(.horizontal, ChromeMetrics.edgeInset)
        .padding(.top, deviceIsLandscape ? 4 : ChromeMetrics.edgeInset)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
            keyboardBarTop = frame.minY
            keyboardBarHeight = frame.height
        }
    }

    @ViewBuilder
    private var dictationOverlay: some View {
        switch dictation.state {
        case .listening:
            DictationOverlay(dictation: dictation, finish: { dictation.finish() }, cancel: { dictation.cancel() })
        case .denied, .unavailable:
            DictationNotice(denied: dictation.state == .denied) { dictation.dismissMessage() }
        case .idle:
            EmptyView()
        }
    }

    /// Holds the iPhone keyboard's focus and receives its edits, but is not drawn: the strip takes the room a text field had.
    /// Installed with the surface, not inside the bar: there the keyboard could only start rising after the bar was built.
    var hiddenTypingField: some View {
        // Read here, where the screen observes it. The focus is given up while a cover is over the session and taken back after it, so the keyboard returns only if it was open.
        let isUnderCover = model.connectingCover.holdsKeyboard
        return KeyboardTypingCapture(
            model: model,
            isLarge: false,
            isFocused: Binding(
                get: { model.showKeyboard && !isUnderCover },
                set: { model.showKeyboard = $0 }
            )
        )
        .frame(width: 2, height: 2)
        .opacity(0.02)
        .task(id: isUnderCover) {
            guard !isUnderCover, (try? await Task.sleep(for: .seconds(1))) != nil, !model.showKeyboard else { return }
            KeyboardPreload.runOnce()
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension SessionSurface {
    /// Always in the same place: nobody goes looking for it along a scrolling strip.
    private var returnKey: some View {
        StripKey(label: .symbol("return"), name: String(localized: "Return")) { sendKey(keyCode: MacKeyCode.returnKey, modifiers: []) }
    }

    var hideKeyboardKey: some View {
        KeyboardDoneKey { model.showKeyboard = false }
    }
}
