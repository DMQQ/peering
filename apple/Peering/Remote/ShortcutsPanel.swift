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

            // Swapped without animation: the picker is taller than the sets, and any transition read as the keys rising in from the bottom of the panel.
            if model.latchedModifiers.isEmpty {
                ShortcutSets(application: application, functionKeys: functionKeys)
            } else {
                ComboKeyPicker()
            }

            ModifierBar(large: true)

            arrowCluster
        }
        .padding(10)
        // The picker is taller than the sets, so the swap moved the modifier keys, and the glass under them followed with a slide that read as the buttons animating for no reason.
        .transaction(value: model.latchedModifiers.isEmpty) { $0.disablesAnimations = true }
    }
}
