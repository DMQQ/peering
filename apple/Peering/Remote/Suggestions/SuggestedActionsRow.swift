import PeeringKit
import RemoteCore
import SwiftUI

/// Up to six shortcuts picked for the app being watched, above the shortcut sets. Absent when a whole display is shown or the setting is off.
struct SuggestedActionsRow: View {
    @Environment(SessionModel.self) private var model

    var body: some View {
        if let context = model.suggestionContext {
            VStack(alignment: .leading, spacing: 6) {
                Label(String(localized: "Suggested"), systemImage: "sparkle")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                LazyVGrid(columns: ShortcutSets.columns, spacing: 8) {
                    ForEach(ActionSuggester.shared.suggestions(for: context)) { action in
                        Button { send(action) } label: {
                            VStack(spacing: 2) {
                                Image(systemName: action.symbol).font(.system(size: 14, weight: .medium))
                                Text(action.title)
                                    .font(.system(size: 9, weight: .medium))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                            .padding(.horizontal, 8)
                            .keyChip()
                        }
                        .buttonStyle(RailButtonStyle(scale: 0.86, haptic: true))
                        .accessibilityLabel(action.title)
                    }
                }
            }
            .padding(.bottom, 10)
            .overlay(alignment: .bottom) { Hairline() }
            .padding(.bottom, 4)
            // Keyed on the cache key, not the context: a title that ticks restarted the wait each time, so the model was never asked.
            .task(id: context.cacheKey) { await ActionSuggester.shared.refresh(context) }
        }
    }

    private func send(_ action: SuggestedAction) {
        model.send(.keyDown(keyCode: action.keyCode, modifiers: action.modifiers))
        model.send(.keyUp(keyCode: action.keyCode, modifiers: action.modifiers))
    }
}

#if DEBUG
#Preview("Suggested for Safari") {
    let model: SessionModel = {
        let model = SessionModel.preview(.connected(.lan))
        model.activeSession?.macFocus.frontmostApp = FrontmostApp(name: "Safari", bundleIdentifier: "com.apple.Safari")
        return model
    }()
    SuggestedActionsRow()
        .environment(model)
        .padding()
        .background(ColorPalette.backdrop)
        .preferredColorScheme(.dark)
}
#endif
