import PeeringKit
import RemoteCore
import SwiftUI

/// Shown in the shortcuts panel while a modifier is latched: the letters, digits and symbols that finish the combo, so ⇧⌘4 needs no phone keyboard.
struct ComboKeyPicker: View {
    @Environment(SessionModel.self) private var model

    private static let columns = Array(repeating: GridItem(.flexible(), spacing: 5), count: 10)

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(model.latchedModifiers.label)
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
                    comboKey(key.label, keyCode: key.keyCode)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 6), spacing: 5) {
                ForEach(Array(MediaKey.functionKeyCodes.enumerated()), id: \.offset) { index, code in
                    comboKey("F\(index + 1)", keyCode: code)
                }
            }
        }
    }

    private func comboKey(_ label: String, keyCode: UInt16) -> some View {
        Button {
            model.sendCombo(keyCode: keyCode)
        } label: {
            Text(label)
                .font(.system(size: label.count > 1 ? 12 : 15, weight: .medium))
                .frame(maxWidth: .infinity, minHeight: 34)
                .glassSurface(in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(RailButtonStyle(scale: 0.86, haptic: true))
        .gridCellColumns(label == "space" ? 2 : 1)
        .accessibilityLabel(String(localized: "\(model.latchedModifiers.label) \(label)"))
    }
}
