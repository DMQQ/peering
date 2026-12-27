import SwiftUI
import os

private let loaderLog = Logger(subsystem: "pl.dmq.peering", category: "connecting-screen")

extension View {
    /// Which loading screen is up, from which step to which and with or without its picture: a blink is one of these leaving as another arrives, and only the order on a device shows which.
    /// Each step and the picture's arrival used to get a line of their own, a tenth of an export, and said nothing the session's own lines had not.
    func logsLoader(_ name: String, step: Int, hasWallpaper: Bool) -> some View {
        onAppear { loaderLog.notice("loader \(name, privacy: .public) appeared, step \(step), wallpaper \(hasWallpaper)") }
            .onDisappear { loaderLog.notice("loader \(name, privacy: .public) disappeared at step \(step), wallpaper \(hasWallpaper)") }
    }
}
