import SwiftUI

/// Where the hub's pages sit, in tabs. An object of its own, read only by the strip and the pages' offset: as state on the hub, each move of a finger rebuilt all three pages, twice.
@MainActor @Observable
final class HubPaging {
    /// Where a finger holds the pages (1.4 is between Terminals and Files); nil when they rest on the selected tab.
    var progress: CGFloat?
    /// Driven on its own, not read off the tab, so the slide that finishes a drag is animated whether or not the tab changed.
    fileprivate(set) var position: CGFloat

    init(tab: HubTab) { position = CGFloat(tab.index) }
}

/// Slides the pages to where `paging` has them.
struct HubPageSlide: ViewModifier {
    let paging: HubPaging
    let tab: HubTab
    let pageWidth: CGFloat

    func body(content: Content) -> some View {
        content
            .offset(x: -pageWidth * paging.position)
            .onChange(of: tab) { _, tab in
                if paging.progress == nil { settle(on: tab) }
            }
            .onChange(of: paging.progress) { _, progress in
                guard let progress else { return settle(on: tab) }
                var instant = Transaction()
                instant.disablesAnimations = true
                withTransaction(instant) { paging.position = progress }
            }
    }

    private func settle(on tab: HubTab) {
        withAnimation(HubTabs.settle) { paging.position = CGFloat(tab.index) }
    }
}
