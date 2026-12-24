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

/// Each key carries its own plain glass, like the modifier keys under it. A shared container that merged them redrew all sixty on every frame of a press and made the keys slow, so there is none, and the glass is not interactive.
private struct ComboKeyFace: View {
    let label: String
    @Environment(\.controlIsPressed) private var isPressed

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        Text(label)
            .font(.system(size: label.count > 1 ? 12 : 15, weight: .medium))
            .foregroundStyle(ColorPalette.ink)
            .frame(maxWidth: .infinity, minHeight: 34)
            .glassSurface(in: shape)
            .overlay(shape.fill(isPressed ? ColorPalette.pressedFill : .clear))
            .contentShape(shape)
    }
}

/// The flash and the impact of the session's other keys, without their scale: a grid of keys that each shrink reads as the grid shifting.
private struct ComboKeyStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .environment(\.controlIsPressed, configuration.isPressed)
            .animation(.highlight(configuration.isPressed), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light, intensity: 0.7), trigger: configuration.isPressed) { _, pressed in
                pressed
            }
    }
}
