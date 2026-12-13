import PeeringKit
import RemoteCore
import SwiftUI

/// Shown in the shortcuts panel while a modifier is latched: the letters, digits and symbols that finish the combo, so ⇧⌘4 needs no phone keyboard.
struct ComboKeyPicker: View {
    @Environment(SessionModel.self) private var model

    private static let columns = Array(repeating: GridItem(.flexible(), spacing: 5), count: 10)

    var body: some View {
        let latched = model.latchedModifiers.label
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(latched)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(ColorPalette.ink)
                    .contentTransition(.numericText())
                Text(String(localized: "+ next key"))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .glassSurface(in: Capsule())
            .animation(Motion.tap, value: model.latchedModifiers)
            LazyVGrid(columns: Self.columns, spacing: 5) {
                ForEach(ComboKeys.all, id: \.keyCode) { key in
                    comboKey(key.label, keyCode: key.keyCode, latched: latched)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 6), spacing: 5) {
                ForEach(Array(MediaKey.functionKeyCodes.enumerated()), id: \.offset) { index, code in
                    comboKey("F\(index + 1)", keyCode: code, latched: latched)
                }
            }
        }
        .glassGroup()
    }

    private func comboKey(_ label: String, keyCode: UInt16, latched: String) -> some View {
        Button {
            model.sendCombo(keyCode: keyCode)
        } label: {
            ComboKeyFace(label: label)
        }
        .buttonStyle(ComboKeyStyle())
        .gridCellColumns(label == "space" ? 2 : 1)
        .accessibilityLabel(String(localized: "\(latched) \(label)"))
    }
}

/// Draws its own press: inside ``glassGroup()`` a scale or fade applied above the glass shrinks the glass but leaves the label full size and off its centre, so the label and the glass's shape shrink separately here.
private struct ComboKeyFace: View {
    let label: String
    @Environment(\.controlIsPressed) private var isPressed

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        Text(label)
            .font(.system(size: label.count > 1 ? 12 : 15, weight: .medium))
            .frame(maxWidth: .infinity, minHeight: 34)
            .scaleEffect(isPressed ? 0.86 : 1)
            .opacity(isPressed ? 0.6 : 1)
            .glassSurface(in: shape.inset(by: isPressed ? 2.5 : 0))
            .contentShape(shape)
    }
}

/// ``RailButtonStyle`` without its scale and fade, which ``ComboKeyFace`` draws inside the glass.
private struct ComboKeyStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .environment(\.controlIsPressed, configuration.isPressed)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light, intensity: 0.7), trigger: configuration.isPressed) { _, pressed in
                pressed
            }
    }
}
