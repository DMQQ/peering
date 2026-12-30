import SwiftUI

/// How far each hub page has scrolled. Read only by the bar's blur and inline title: as state on the hub, every step of a scroll rebuilt all three pages.
@MainActor @Observable
final class HubScroll {
    var offsets: [HubTab: CGFloat] = [:]
}

struct HubScrolledBackdrop: View {
    let scroll: HubScroll
    let tab: HubTab

    var body: some View { HubBarBackdrop(offset: scroll.offsets[tab] ?? 0) }
}

struct HubInlineTitle: View {
    let text: String
    let scroll: HubScroll
    let tab: HubTab

    var body: some View {
        Text(verbatim: text)
            .font(.headline)
            .opacity(HubBarBackdrop.inlineTitle(forOffset: scroll.offsets[tab] ?? 0))
    }
}
