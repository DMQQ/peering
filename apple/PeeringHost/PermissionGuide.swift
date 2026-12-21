import AppKit
import SwiftUI

/// The three things to do for one permission, with a drawn copy of the switch to look for. Drawn, not a screenshot: System Settings changes between macOS versions and languages, and a stale picture is worse than none.
struct PermissionGuide: View {
    let steps: [String]
    let reassurance: String

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 24) {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text("\(index + 1)")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(HostPalette.ink)
                                .frame(width: 18, height: 18)
                                .background(Color.white.opacity(0.14), in: Circle())
                            Text(step)
                                .font(.callout)
                                .foregroundStyle(HostPalette.ink.opacity(0.9))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                Spacer(minLength: 0)
                SettingsSwitchMock()
            }
            Text(reassurance)
                .hostCaption(HostPalette.faint)
        }
    }
}

/// The row to look for in System Settings: the app, and its switch turned on.
private struct SettingsSwitchMock: View {
    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .frame(width: 26, height: 26)
            Text("Peering")
                .font(.system(size: 13, weight: .medium))
            Spacer(minLength: 14)
            Capsule()
                .fill(HostPalette.accent)
                .frame(width: 36, height: 21)
                .overlay(alignment: .trailing) {
                    Circle().fill(.white).frame(width: 17, height: 17).padding(.trailing, 2)
                }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(width: 200)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityHidden(true)
    }
}
