import PeeringKit
import RemoteCore
import SwiftUI

/// The Mac host's own settings, changed from here. Resolution, frame rate and larger text are this phone's choices, kept for every Mac and applied while it streams; the rest are the connected Mac's and take effect there.
extension SettingsTab {
    var macHostSection: some View {
        Controls.card(String(localized: "Mac host"), footer: macHostFooter) {
            AnyView(VStack(alignment: .leading, spacing: 12) { macStreamRows })
            Controls.divider
            AnyView(VStack(alignment: .leading, spacing: 12) { macPowerRows }.opacity(model.canChangeMacHost ? 1 : 0.5).disabled(!model.canChangeMacHost))
        }
    }

    private var macHostFooter: String {
        model.canChangeMacHost
            ? String(localized: "Resolution, frame rate and screen size are yours: the Mac uses them while you are connected and goes back to its own afterwards. The rest change the Mac itself.")
            : String(localized: "Connect to a Mac to change its power settings. Your own stream choices are kept and sent when you connect.")
    }

    @ViewBuilder private var macStreamRows: some View {
        Controls.picker(String(localized: "Capture resolution"), systemImage: "rectangle.compress.vertical", selection: macStreamBinding(
            shown: \.captureResolution, stored: $macResolutionChoice, fallback: "full"
        ) { HostSettings(captureResolution: $0) }) {
            Text("Full").tag("full")
            Text("3/4").tag("threeQuarter")
            Text("Half").tag("half")
        }

        Controls.divider

        Controls.picker(String(localized: "Frame rate"), systemImage: "speedometer", selection: macStreamBinding(
            shown: \.captureFrameRate, stored: $macFrameRateChoice, fallback: 60
        ) { HostSettings(captureFrameRate: $0) }) {
            Text("30 fps").tag(30)
            Text("60 fps").tag(60)
        }

        Controls.divider

        Controls.picker(String(localized: "Video codec"), systemImage: "film.stack", selection: macStreamBinding(
            shown: \.captureCodec, stored: $macCodecChoice, fallback: "hevc"
        ) { HostSettings(captureCodec: $0) }) {
            Text("HEVC").tag("hevc")
            Text("H.264").tag("h264")
        }

        Controls.divider

        Controls.row(String(localized: "Mac screen size"), systemImage: "textformat.size") {
            Text(macScreenScaleChoice == 0 ? String(localized: "Normal") : "+\(macScreenScaleChoice)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        ScreenScaleSlider(
            steps: model.macHostSettings?.screenScaleSteps ?? 4,
            current: macScreenScaleChoice
        ) { step in
            macScreenScaleChoice = step
            model.changeMacHost(HostSettings(screenScale: step))
        }
    }

    @ViewBuilder private var macPowerRows: some View {
        Controls.toggle(String(localized: "Keep Mac awake"), systemImage: "moon.zzz", isOn: macBinding(\.keepMacAwake, fallback: false) {
            HostSettings(keepMacAwake: $0)
        })

        Controls.divider

        Controls.toggle(String(localized: "Also keep awake on battery"), systemImage: "battery.100", isOn: macBinding(\.keepAwakeOnBattery, fallback: false) {
            HostSettings(keepAwakeOnBattery: $0)
        })

        Controls.divider

        macScheduleRows

        Controls.divider

        macLidCloseRow

        Controls.divider

        Controls.row(String(localized: "Daily wake"), systemImage: "alarm") {
            Text(model.macHostSettings?.wakeScheduleHour.map { Self.hourText($0) } ?? String(localized: "Off, set at the Mac"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var macScheduleRows: some View {
        let scheduled = macBinding(\.keepAwakeScheduleEnabled, fallback: false) { HostSettings(keepAwakeScheduleEnabled: $0) }
        Controls.toggle(String(localized: "Keep awake only on a schedule"), systemImage: "calendar.badge.clock", isOn: scheduled)
        if scheduled.wrappedValue {
            Controls.divider
            Controls.picker(String(localized: "From"), systemImage: "sunrise", selection: macBinding(\.keepAwakeStartHour, fallback: 8) {
                HostSettings(keepAwakeStartHour: $0)
            }) { ForEach(0..<24, id: \.self) { Text(Self.hourText($0)).tag($0) } }
            Controls.divider
            Controls.picker(String(localized: "Until"), systemImage: "sunset", selection: macBinding(\.keepAwakeEndHour, fallback: 20) {
                HostSettings(keepAwakeEndHour: $0)
            }) { ForEach(0..<24, id: \.self) { Text(Self.hourText($0)).tag($0) } }
        }
    }

    /// Switching it on the first time needs an administrator password typed at the Mac, so until the Mac says that is done the switch can only be turned off.
    @ViewBuilder private var macLidCloseRow: some View {
        let ready = model.macHostSettings?.lidCloseRuleInstalled == true
        let isOn = Binding(
            get: { model.macHostSettings?.keepRunningWithLidClosed ?? false },
            set: { model.changeMacHost(HostSettings(keepRunningWithLidClosed: $0)) }
        )
        Controls.toggle(String(localized: "Keep running with the lid closed"), systemImage: "laptopcomputer", isOn: isOn)
            .disabled(!ready && !isOn.wrappedValue)
        if !ready, !isOn.wrappedValue {
            Text("Turn this on once at the Mac first. It asks for a password there that cannot be typed from here.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private static func hourText(_ hour: Int) -> String {
        String(format: "%02d:00", hour)
    }

    /// The Mac's value when it has said one, else what was chosen here, else the Mac's own default; a change is remembered and sent in one step.
    private func macStreamBinding<Value: Hashable>(
        shown: KeyPath<HostSettings, Value?>,
        stored: Binding<Value>,
        fallback: Value,
        patch: @escaping (Value) -> HostSettings
    ) -> Binding<Value> {
        Binding(
            get: { model.macHostSettings?[keyPath: shown] ?? stored.wrappedValue },
            set: {
                stored.wrappedValue = $0
                model.changeMacHost(patch($0))
            }
        )
    }

    private func macBinding<Value>(_ keyPath: KeyPath<HostSettings, Value?>, fallback: Value, patch: @escaping (Value) -> HostSettings) -> Binding<Value> {
        Binding(
            get: { model.macHostSettings?[keyPath: keyPath] ?? fallback },
            set: { model.changeMacHost(patch($0)) }
        )
    }
}
