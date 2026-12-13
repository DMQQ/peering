import SwiftUI

/// The session screen's shortcuts panel. Its own view so that what it reads from the model, the latched modifiers and the typed preview, re-evaluates only the panel: read in ``SessionSurface``, each modifier press rebuilt the whole screen, picture and chrome included.
struct ShortcutsPanel: View {
    @Environment(SessionModel.self) private var model
    let application: (name: String, row: AnyView)?
    let functionKeys: AnyView
    let arrowCluster: AnyView

    var body: some View {
        VStack(spacing: 8) {
            if model.showKeyboard, !model.typedPreview.isEmpty {
                HStack {
                    Text(model.typedPreview)
                        .font(.system(.footnote, design: .monospaced))
                        .lineLimit(1)
                        // Head-truncate so the most-recently-typed characters stay visible
                        // when the preview is wider than the available space.
                        .truncationMode(.head)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            ZStack {
                if model.latchedModifiers.isEmpty {
                    ShortcutSets(application: application, functionKeys: functionKeys)
                        .transition(.opacity)
                } else {
                    ComboKeyPicker()
                        .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .bottom)))
                }
            }
            .animation(Motion.settle, value: model.latchedModifiers.isEmpty)

            ModifierBar(large: true)

            arrowCluster
        }
        .padding(10)
    }
}
