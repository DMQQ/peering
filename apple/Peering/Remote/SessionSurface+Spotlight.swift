import PeeringKit
import RemoteCore
import SwiftUI

extension SessionSurface {
    /// The large header's buttons, under the search field until something is typed.
    var spotlightTiles: AnyView {
        guard showsSpotlight else { return AnyView(EmptyView()) }
        return AnyView(VStack(spacing: 8) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                AnyView(panelTiles)
            }
            HoldToDisconnectButton { model.disconnect() }
        }
        .simultaneousGesture(TapGesture().onEnded { showsSpotlight = false }))
    }

    /// The same buttons, found by name.
    var spotlightCommands: [SpotlightEntry] {
        guard showsSpotlight else { return [] }
        func command(_ id: String, _ title: String, _ symbol: String, _ run: @escaping @MainActor () -> Void) -> SpotlightEntry {
            SpotlightEntry("surface:\(id)", .actions, title, symbol: symbol, action: .surface(run))
        }
        var commands = [
            command("sound", model.hostAudioMuted ? String(localized: "Unmute") : String(localized: "Mute"), model.hostAudioMuted ? "speaker.wave.2" : "speaker.slash") { model.hostAudioMuted.toggle() },
            command("screenshot", String(localized: "Screenshot"), "camera") { ScreenshotShare.present(hostName: model.hostName) },
            command("immersive", String(localized: "Immersive"), "arrow.up.left.and.arrow.down.right") { enterImmersive() },
            command("darken", model.privacyModeEnabled ? String(localized: "Restore") : String(localized: "Darken"), model.privacyModeEnabled ? "sun.max" : "sun.min") { model.setPrivacyMode(!model.privacyModeEnabled) },
            command("connect", String(localized: "Connect"), "macbook.and.iphone") { model.stepAwayFromSession() },
            command("terminal", String(localized: "Terminal"), "terminal") { showsTerminals = true },
            command("mode", String(localized: "Mode"), "square.grid.2x2") { openModePicker() },
            command("disconnect", String(localized: "Disconnect"), "xmark") { model.disconnect() },
        ]
        if canReturnToMosaic {
            commands.append(command("mosaic", String(localized: "Mosaic"), "rectangle.split.2x2") { animateBackToMosaic() })
        }
        return commands
    }
}
