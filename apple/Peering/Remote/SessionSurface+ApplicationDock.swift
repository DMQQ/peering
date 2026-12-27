import PeeringKit
import RemoteCore
import SwiftUI

extension SessionSurface {
    static let trayIconSize: CGFloat = 46

    var applicationDockItems: [CaptureSourceDescriptor] {
        model.catalog?.applications ?? []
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
            && descriptor.bundleIdentifier == model.requestedApplicationBundleID
        let windows = applicationWindows(of: descriptor)

        return Button {
            withAnimation(Motion.settle) {
                if let bundle = descriptor.bundleIdentifier {
                    if !model.asksWhichWindow(of: bundle) { model.toggleApplication(bundle) }
                } else {
                    model.selectSource(descriptor)
                }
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
                .strokeBorder(isOnScreen ? ColorPalette.accent : .clear, lineWidth: 3)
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
            .modifier(LaunchSpinner(isLaunching: descriptor.bundleIdentifier.map(model.isLaunching) ?? false, cornerRadius: Self.trayIconSize * (11.0 / 42.0)))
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
            if let bundle = descriptor.bundleIdentifier {
                Section {
                    ForEach(model.appActions(bundleIdentifier: bundle, name: descriptor.title, isRunning: true)) { action in
                        Button(role: action.isDestructive ? .destructive : nil, action: action.perform) {
                            Label(action.title, systemImage: action.symbol)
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
        return model.catalog?.windows(ofApplication: bundle) ?? []
    }
}
