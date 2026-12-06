import SwiftUI

extension SessionSurface {
    /// The drawn Mac keyboard, the only keyboard a session uses: keys go straight to the Mac, so there is no text field. Clear of both screen edges for a screen protector's rim, and reaching into the home indicator's band.
    var macKeyboardBar: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: ChromeMetrics.cornerRadius, topTrailingRadius: ChromeMetrics.cornerRadius, style: .continuous)
        return VStack(spacing: 6) {
            closeHandle
            if dictation.isActive {
                dictationOverlay
            } else {
                MacKeyboardView(isCompact: deviceIsLandscape, onHide: { model.showKeyboard = false }, onDictate: {
                    dictation.start { [model] spoken in model.insertDictation(spoken) }
                })
            }
        }
        .animation(Motion.settle, value: dictation.state)
        .padding(.horizontal, 14)
        .padding(.bottom, deviceIsLandscape ? 0 : -12)
        .background { Color.clear.glassSurface(in: shape).ignoresSafeArea(edges: .bottom) }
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

    /// Tap it or pull it down to close the keyboard.
    private var closeHandle: some View {
        Capsule()
            .fill(Color.white.opacity(0.32))
            .frame(width: 38, height: 5)
            .frame(maxWidth: .infinity)
            .frame(height: 16)
            .contentShape(Rectangle())
            .onTapGesture { model.showKeyboard = false }
            .gesture(
                DragGesture(minimumDistance: 4).onEnded { drag in
                    if drag.translation.height > 40 { model.showKeyboard = false }
                }
            )
            .accessibilityElement()
            .accessibilityLabel("Hide keyboard")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { model.showKeyboard = false }
    }
}
