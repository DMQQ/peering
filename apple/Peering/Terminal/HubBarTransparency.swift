import SwiftUI
import UIKit

extension View {
    /// The navigation bar with no background of its own at any scroll position. The app's appearance proxy gives the bar a blurred background once content scrolls, which `toolbarBackground(.hidden)` did not remove: it cut the page off at the bar's edge, so nothing scrolled under the notch.
    func clearNavigationBar() -> some View {
        background(ClearBar())
    }
}

extension View {
    /// iOS 26 puts its own dimmed, hard-edged band over the top of a scroll view that runs under a bar, which was the opaque header; the hub draws its own soft blur there.
    @ViewBuilder
    func hidingTopScrollEdgeEffect() -> some View {
        if #available(iOS 26.0, *) {
            scrollEdgeEffectHidden(true, for: .top)
        } else {
            self
        }
    }
}

private struct ClearBar: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Controller { Controller() }
    func updateUIViewController(_ controller: Controller, context: Context) {}

    final class Controller: UIViewController {
        private var saved: (standard: UINavigationBarAppearance, compact: UINavigationBarAppearance?, edge: UINavigationBarAppearance?)?

        /// Not `viewWillAppear`: this controller is a background child of the page, which gets no appearance calls of its own, and its navigation controller is only reachable once it is in the hierarchy.
        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            guard saved == nil, let bar = navigationController?.navigationBar else { return }
            saved = (bar.standardAppearance, bar.compactAppearance, bar.scrollEdgeAppearance)
            let clear = bar.standardAppearance.copy()
            clear.backgroundEffect = nil
            clear.backgroundColor = .clear
            clear.shadowColor = .clear
            bar.standardAppearance = clear
            bar.compactAppearance = clear
            bar.scrollEdgeAppearance = clear
        }

        override func willMove(toParent parent: UIViewController?) {
            super.willMove(toParent: parent)
            guard parent == nil, let bar = navigationController?.navigationBar, let saved else { return }
            bar.standardAppearance = saved.standard
            bar.compactAppearance = saved.compact
            bar.scrollEdgeAppearance = saved.edge
            self.saved = nil
        }
    }
}
