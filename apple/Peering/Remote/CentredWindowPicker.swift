import RemoteCore
import SwiftUI

/// The dock's window card in the middle of the screen, for taps that have no dock icon to stand over.
struct CentredWindowPicker: ViewModifier {
    @Environment(SessionModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    private let requests = WindowPickerRequests.shared

    func body(content: Content) -> some View {
        content
            .overlay {
                ZStack {
                    if let app {
                        Color.black.opacity(0.5)
                            .ignoresSafeArea()
                            .onTapGesture { close() }
                            .accessibilityHidden(true)
                            .transition(.opacity)
                        // Scrolls for a phone held sideways, where the card with its actions is taller than the screen.
                        ViewThatFits(in: .vertical) {
                            card(app)
                            ScrollView { card(app) }
                                .scrollIndicators(.hidden)
                        }
                        .frame(width: DockAppWindowsPanel.width)
                        .padding(.vertical, ChromeMetrics.edgeInset)
                        .transition(reducesMotion ? .opacity : .scale(scale: 0.92).combined(with: .opacity))
                    }
                }
                .animation(.snappy(duration: 0.22, extraBounce: 0), value: app?.id)
            }
            .onDisappear { close() }
            .onChange(of: model.phase) { _, phase in if phase != .ready { close() } }
    }

    private func card(_ app: DockApp) -> some View {
        DockAppWindowsPanel(app: app, tipOffset: nil, close: close)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var app: DockApp? {
        guard let bundle = requests.bundleIdentifier, let catalog = model.catalog,
              let window = catalog.windows(ofApplication: bundle).first
        else { return nil }
        let running = catalog.applications.first { $0.bundleIdentifier == bundle }
        return DockApp(bundleIdentifier: bundle, title: running?.title ?? window.subtitle ?? window.title, icon: running?.iconPNGData ?? window.iconPNGData, isRunning: true)
    }

    private func close() {
        requests.bundleIdentifier = nil
    }
}
