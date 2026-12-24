import SwiftUI

/// A past launch, as the history sheet lists it.
struct HistoryEntry: Identifiable {
    let id: String
    let symbol: String
    let title: String
    let detail: String
    let date: Date
    let isLive: Bool
    let isEnabled: Bool
    /// Asked on the row itself, so the dialog opens from the thing it is about.
    var confirmation: HistoryConfirmation?
    /// The conversation shown on a long press, for entries whose transcript is on the phone.
    var peek: (() -> AnyView)?
    let run: () -> Void

    func matches(_ query: String) -> Bool {
        let query = query.trimmingCharacters(in: .whitespaces)
        return query.isEmpty || title.localizedCaseInsensitiveContains(query) || detail.localizedCaseInsensitiveContains(query)
    }
}

struct HistoryConfirmation {
    let title: LocalizedStringKey
    let message: LocalizedStringKey
    let proceed: LocalizedStringKey
}
