import PeeringKit
import MessageUI
import RemoteCore
import SSHCore
import SwiftUI
import UIKit

extension SettingsTab {
    var deviceSection: some View {
        Controls.card(
            String(localized: "This device")
        ) {
            Controls.row(String(localized: "Device name"), systemImage: AdaptiveLayout.deviceSymbol, stacksAtLargeText: true) {
                TextField("Name shown to Macs", text: $deviceNameDraft)
                    .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
                    .foregroundStyle(.secondary)
                    .textInputAutocapitalization(.words)
                    .submitLabel(.done)
                    .focused($deviceNameFocused)
                    .onSubmit {
                        commitDeviceName()
                        deviceNameFocused = false
                    }
            }
        }
    }

    /// Rows split into erased groups: as one list the section's type overflowed the main thread's stack while being
    /// demangled (SIGSEGV in `decodeMangledType` under `controlsSection`).
    var controlsSection: some View {
        Controls.card(String(localized: "Session controls")) {
            NavigationLink {
                DockEditorScreen()
            } label: {
                Controls.row(String(localized: "Dock"), systemImage: "dock.rectangle") {
                    Image(systemName: "chevron.right").foregroundStyle(.secondary)
                }
            }
            .buttonStyle(SettingsRowStyle())
            .foregroundStyle(ColorPalette.ink)
            Controls.divider
            AnyView(VStack(alignment: .leading, spacing: 12) { controlsPictureRows })
            Controls.divider
            AnyView(VStack(alignment: .leading, spacing: 12) { controlsTypingRows })
            Controls.divider
            AnyView(VStack(alignment: .leading, spacing: 12) { controlsStatRows })
        }
    }

    @ViewBuilder private var controlsStatRows: some View {
        Controls.toggle(String(localized: "Show ping"), systemImage: "timer", isOn: $showsPingInPill)
        Controls.divider
        Controls.toggle(String(localized: "Show video stats"), systemImage: "waveform.path.ecg", isOn: $showsVideoStatsInPill)
    }

    @ViewBuilder private var controlsPictureRows: some View {
        Controls.toggle(String(localized: "Ask what to open when I connect"), systemImage: "square.grid.2x2", isOn: $asksSessionModeOnConnect)

        Controls.divider

        Controls.picker(String(localized: "Pointer speed"), systemImage: "gauge.with.dots.needle.67percent", selection: Binding(
            get: { model.pointerSpeed },
            set: { model.setPointerSpeed($0) }
        )) {
            ForEach(SessionModel.pointerSpeeds, id: \.self) { speed in
                Text("\(speed, format: .number)×").tag(speed)
            }
        }
    }

    @ViewBuilder private var controlsTypingRows: some View {
        Controls.toggle(
            String(localized: "Open keyboard for text fields"),
            systemImage: "keyboard.badge.ellipsis",
            isOn: $opensKeyboardForTextFields
        )

        Controls.divider

        Controls.toggle(
            String(localized: "Zoom in on text fields"),
            systemImage: "text.magnifyingglass",
            isOn: $zoomsToTextFields
        )

        Controls.divider

        Controls.toggle(String(localized: "Suggested actions"), systemImage: "sparkles", isOn: $suggestsActions)

        Controls.divider

        Controls.toggle(
            String(localized: "Close panels after selecting"),
            systemImage: "rectangle.on.rectangle",
            isOn: $hidesPanelAfterSelect
        )
    }
}
