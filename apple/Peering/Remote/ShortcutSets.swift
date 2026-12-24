import RemoteCore
import SwiftUI
import UIKit

struct ShortcutSets: View {
    let application: (name: String, row: AnyView)?
    let functionKeys: AnyView

    private enum Set: Hashable { case application, suggested, macros, functionKeys }

    @Environment(SessionModel.self) private var model

    @State private var chosen: Set?
    @State private var keysHeight: CGFloat?

    private static let keysMaxHeight: CGFloat = 208

    static let columns = [GridItem(.adaptive(minimum: 76), spacing: 8)]

    private var sets: [(Set, String)] {
        var sets: [(Set, String)] = []
        if let application { sets.append((.application, application.name)) }
        if model.suggestionContext != nil { sets.append((.suggested, String(localized: "Suggested"))) }
        sets.append((.macros, String(localized: "Shortcuts")))
        sets.append((.functionKeys, "F1–F12"))
        return sets
    }

    private var shown: Set {
        if let chosen, sets.contains(where: { $0.0 == chosen }) { return chosen }
        return application == nil ? .macros : .application
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Shortcut set", selection: Binding(
                get: { shown },
                set: { chosen = $0 }
            )) {
                ForEach(sets, id: \.0) { set, title in
                    Text(title).tag(set)
                }
            }
            .pickerStyle(.segmented)

            // Built once and sized to its content: a ViewThatFits of the keys and the keys in a scroll view built every key
            // button twice, which was most of the panel's opening hitch.
            ScrollView(.vertical, showsIndicators: false) {
                keys.onGeometryChange(for: CGFloat.self, of: \.size.height) { keysHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: keysHeight.map { min($0, Self.keysMaxHeight) } ?? Self.keysMaxHeight)
            // Swapped in one step: a crossfade kept both grids alive while the panel resized under them, which stuttered.
            .id(shown)
        }
        .padding(.bottom, 6)
        .overlay(alignment: .bottom) { Hairline() }
    }
}

extension ShortcutSets {
    @ViewBuilder
    private var keys: some View {
        switch shown {
        case .application: application?.row
        case .suggested: SuggestedActionsRow()
        case .macros: MacroBar()
        case .functionKeys: functionKeys
        }
    }
}

/// A rule between groups of controls that must not read as one block.
struct Hairline: View {
    var body: some View {
        Rectangle()
            .fill(.white.opacity(0.12))
            .frame(height: 0.5)
            .accessibilityHidden(true)
    }
}
