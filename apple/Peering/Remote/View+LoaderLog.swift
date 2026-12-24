import SwiftUI
import os

private let loaderLog = Logger(subsystem: "pl.dmq.peering", category: "connecting-screen")

extension View {
    /// Which loading screen is up, at which step and with or without its picture: a blink is one of these leaving as another arrives, and only the order on a device shows which.
    func logsLoader(_ name: String, step: Int, hasWallpaper: Bool) -> some View {
        onAppear { loaderLog.notice("loader \(name, privacy: .public) appeared, step \(step), wallpaper \(hasWallpaper)") }
            .onDisappear { loaderLog.notice("loader \(name, privacy: .public) disappeared") }
            .onChange(of: step) { _, new in loaderLog.notice("loader \(name, privacy: .public) step \(new)") }
            .onChange(of: hasWallpaper) { _, new in loaderLog.notice("loader \(name, privacy: .public) wallpaper \(new)") }
    }
}
