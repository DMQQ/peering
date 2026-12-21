import PeeringKit
import RemoteCore
import SwiftUI

extension SessionSurface {
    static let trayIconSize: CGFloat = 46

    var applicationDockItems: [CaptureSourceDescriptor] {
        model.catalog?.applications ?? []
    }

    var activeApplicationBundleID: String? {
        guard let id = model.activeSourceID,
              let descriptor = model.catalog?.all.first(where: { $0.id == id })
        else { return nil }
        return descriptor.bundleIdentifier
    }

    /// A second tap on the app already in view gives the whole screen back: a single app's window is hard to get out of otherwise. Says whether there was a screen to give.
    @discardableResult
    func showWholeScreen() -> Bool {
        guard let display = model.catalog?.displays.first else { return false }
        withAnimation(Motion.settle) { model.selectSource(display.source) }
        return true
    }

    var applicationTrayIsOffered: Bool {
        !applicationDockItems.isEmpty && !model.showKeyboard
    }

    /// The Mac's running applications, one icon each, in the column under the avatar. Replaces the dock along the bottom edge, which sat where the picture and the home indicator are.
    func applicationTray(maxHeight: CGFloat) -> some View {
        ControlRail(maxHeight: maxHeight) {
            ForEach(applicationDockItems) { application in
                applicationTrayItem(application)
            }
        }
    }

    func applicationTrayItem(_ descriptor: CaptureSourceDescriptor) -> some View {
        let isOnScreen = descriptor.bundleIdentifier != nil
            && descriptor.bundleIdentifier == activeApplicationBundleID
        let windows = applicationWindows(of: descriptor)

        return Button {
            if isOnScreen, showWholeScreen() {
                // Done by the call above.
            } else if descriptor.id != model.activeSourceID {
                // Only when it is not already the source: asking again is a stream torn down and built again for the same window, which the user pays for in black frames.
                withAnimation(Motion.settle) { model.selectSource(descriptor) }
            }
        } label: {
            ApplicationIcon(
                data: descriptor.iconPNGData,
                fallback: "app",
                size: Self.trayIconSize
            )
            .overlay {
                RoundedRectangle(
                    cornerRadius: Self.trayIconSize * (11.0 / 42.0),
                    style: .continuous
                )
                .strokeBorder(isOnScreen ? ColorPalette.accent : .clear, lineWidth: 2)
            }
            .overlay(alignment: .topTrailing) {
                if windows.count > 1 {
                    Text("\(windows.count)")
                        .font(.system(size: 9, weight: .bold).monospacedDigit())
                        .foregroundStyle(ColorPalette.onInk)
                        .padding(.horizontal, 4)
                        .frame(minWidth: 14, minHeight: 14)
                        .background(ColorPalette.accent, in: Capsule())
                        .offset(x: 2, y: -2)
                }
            }
            .padding(2)
            .contentShape(Rectangle())
        }
        .buttonStyle(RailButtonStyle(scale: 0.88, haptic: true))
        .animation(Motion.tap, value: isOnScreen)
        .contextMenu {
            Section(descriptor.title) {
                if windows.isEmpty {
                    Text("No windows open")
                } else {
                    ForEach(windows) { window in
                        Button {
                            withAnimation(Motion.settle) { model.selectSource(window) }
                                        } label: {
                            Label(window.title, systemImage: "macwindow")
                        }
                    }
                }
            }
        }
        .accessibilityLabel(descriptor.title)
        .accessibilityHint("Shows this application on the Mac")
    }

    private func applicationWindows(
        of descriptor: CaptureSourceDescriptor
    ) -> [CaptureSourceDescriptor] {
        let windows = model.catalog?.windows ?? []
        guard let bundle = descriptor.bundleIdentifier else {
            return windows.filter { $0.subtitle == descriptor.title }
        }
        return windows.filter { $0.bundleIdentifier == bundle }
    }
}
