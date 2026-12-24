import PeeringKit
import SwiftUI

/// What the keyboard bar shows while listening: a live waveform, the words as they are recognised, and the two ways out.
struct DictationOverlay: View {
    let dictation: VoiceDictation
    let finish: () -> Void
    let cancel: () -> Void
    var buttonSize: CGFloat = 40

    var body: some View {
        HStack(spacing: 10) {
            DictationRoundButton(symbol: "xmark", filled: false, label: String(localized: "Cancel", table: "Dictation"), size: buttonSize, action: cancel)
            VStack(alignment: .leading, spacing: 6) {
                DictationWaveform(levels: dictation.levels.bars, isLive: dictation.state == .listening)
                    .frame(height: 46)
                    .background { DictationAura(level: dictation.state == .listening ? dictation.levels.bars.last ?? 0 : 0) }
                DictationWords(text: dictation.transcript, placeholder: placeholder)
                    .frame(height: 24)
            }
            DictationRoundButton(symbol: "checkmark", filled: true, label: String(localized: "Done", table: "Dictation"), size: buttonSize, action: finish)
        }
        .padding(.horizontal, 8)
        .transition(.blurReplace)
    }

    private var placeholder: String {
        dictation.state == .listening ? String(localized: "Listening…", table: "Dictation") : ""
    }
}

/// The words as they are recognised: each new one rises in out of a blur, the newest in full white and the older ones fading toward the left edge, so the line reads like a ticker.
private struct DictationWords: View {
    let text: String
    let placeholder: String

    private var words: [String] { text.split(whereSeparator: \.isWhitespace).map(String.init) }

    var body: some View {
        let words = words
        ZStack(alignment: .trailing) {
            if words.isEmpty {
                Text(placeholder)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(.white.opacity(0.5))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity)
            } else {
                // An overlay on an empty box: fixed-size words in the layout itself widen the whole bar with every one said.
                Color.clear.overlay(alignment: .trailing) {
                    HStack(spacing: 6) {
                        // Only the tail can be seen, and every word is a view.
                        ForEach(Array(words.enumerated().suffix(24)), id: \.offset) { index, word in
                            let isNewest = index == words.count - 1
                            Text(word)
                                .font(.system(size: 17, weight: isNewest ? .semibold : .medium))
                                .foregroundStyle(isNewest ? AnyShapeStyle(DictationTint.newestWord) : AnyShapeStyle(.white.opacity(0.7)))
                                .shadow(color: isNewest ? DictationTint.glow : .clear, radius: 7)
                                .lineLimit(1)
                                .fixedSize()
                                .transition(.blurReplace.combined(with: .offset(y: 8)))
                        }
                    }
                    .fixedSize()
                }
            }
        }
        .clipped()
        .mask(
            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.18), .init(color: .black, location: 1)], startPoint: .leading, endPoint: .trailing)
        )
        .animation(.spring(response: 0.38, dampingFraction: 0.82), value: words.count)
        .accessibilityLabel(text)
    }
}

/// Bars that rise with the voice, newest on the right, so the line reads as sound travelling left. Quiet is a row of dots rather than nothing, so it never looks broken.
struct DictationWaveform: View {
    let levels: [Float]
    let isLive: Bool

    var body: some View {
        Canvas { context, size in
            let count = levels.count
            guard count > 0 else { return }
            let pitch = size.width / CGFloat(count)
            let width = max(2, pitch * 0.55)
            for (index, level) in levels.enumerated() {
                let height = max(width, CGFloat(level) * size.height)
                let rect = CGRect(
                    x: CGFloat(index) * pitch + (pitch - width) / 2,
                    y: (size.height - height) / 2,
                    width: width,
                    height: height
                )
                let position = Double(index + 1) / Double(count)
                let colour = DictationTint.bar.mix(with: .white, by: 1 - position)
                context.fill(Path(roundedRect: rect, cornerRadius: width / 2), with: .color(colour.opacity(isLive ? 0.3 + 0.7 * position : 0.3)))
            }
        }
        .animation(.spring(response: 0.16, dampingFraction: 0.7), value: levels)
        .accessibilityHidden(true)
    }
}

/// Shown in the bar's place when listening cannot start.
struct DictationNotice: View {
    let denied: Bool
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "mic.slash")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white.opacity(0.8))
            Text(denied
                ? String(localized: "Turn on Microphone and Speech Recognition for Peering in Settings.", table: "Dictation")
                : String(localized: "Dictation is not available right now.", table: "Dictation"))
                .font(.footnote)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
            if denied {
                Button(String(localized: "Settings", table: "Dictation")) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    dismiss()
                }
                .font(.footnote.weight(.semibold))
            }
            Button(action: dismiss) {
                Image(systemName: "xmark").font(.system(size: 13, weight: .bold))
            }
            .accessibilityLabel(String(localized: "Close", table: "Dictation"))
        }
        .foregroundStyle(.white)
    }
}

struct DictationRoundButton: View {
    let symbol: String
    let filled: Bool
    let label: String
    let size: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(filled ? ColorPalette.onInk : .white)
                .frame(width: size, height: size)
                .background(Circle().fill(filled ? ColorPalette.ink : Color.white.opacity(0.14)))
                .contentShape(Circle())
        }
        .buttonStyle(RailButtonStyle(scale: 0.9, haptic: true))
        .accessibilityLabel(label)
    }
}

/// The one blue the app has, lightened, so speech reads as live without a second hue: the newest bars and word lean toward it, the older ones fade to white and out.
private enum DictationTint {
    static let bar = Color(red: 0.45, green: 0.72, blue: 1.0)
    static let glow = bar.opacity(0.55)
    static let newestWord = LinearGradient(colors: [.white, Color(red: 0.72, green: 0.86, blue: 1.0)], startPoint: .top, endPoint: .bottom)
}

/// A soft light behind the waveform that swells with the voice, so the bar feels like it is listening and not only drawing.
private struct DictationAura: View {
    let level: Float

    var body: some View {
        Capsule()
            .fill(DictationTint.bar)
            .opacity(0.05 + Double(level) * 0.28)
            .blur(radius: 16)
            .padding(.horizontal, 24)
            .animation(.easeOut(duration: 0.14), value: level)
            .accessibilityHidden(true)
    }
}

#if DEBUG
#Preview("Before listening starts") {
    DictationOverlay(dictation: VoiceDictation(), finish: {}, cancel: {})
        .padding()
        .background(ColorPalette.backdrop)
        .preferredColorScheme(.dark)
}

#Preview("Waveform, live and held") {
    let levels: [Float] = (0..<32).map { Float(0.15 + 0.85 * abs(sin(Double($0) / 3))) }
    VStack(spacing: 24) {
        DictationWaveform(levels: levels, isLive: true)
            .frame(height: 46)
        DictationWaveform(levels: levels, isLive: false)
            .frame(height: 46)
    }
    .padding()
    .background(ColorPalette.backdrop)
    .preferredColorScheme(.dark)
}

#Preview("Notices: denied and dismissed") {
    VStack(alignment: .leading, spacing: 16) {
        DictationNotice(denied: true, dismiss: {})
        DictationNotice(denied: false, dismiss: {})
    }
    .padding()
    .background(ColorPalette.backdrop)
    .preferredColorScheme(.dark)
}

#Preview("Round buttons") {
    HStack(spacing: 16) {
        DictationRoundButton(symbol: "xmark", filled: false, label: "Cancel", size: 40, action: {})
        DictationRoundButton(symbol: "checkmark", filled: true, label: "Done", size: 40, action: {})
    }
    .padding()
    .background(ColorPalette.backdrop)
    .preferredColorScheme(.dark)
}
#endif
