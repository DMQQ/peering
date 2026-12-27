import Foundation
import RemoteCore
import SwiftUI

/// The window the keep-awake switches are held inside.
struct KeepAwakeScheduleRow: View {
    @Environment(HostModel.self) private var model
    private var sleep: SleepPreventionController { model.sleepPrevention }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: "clock")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(
                        sleep.keepAwakeScheduleEnabled ? HostPalette.ink : HostPalette.muted
                    )
                    .frame(width: 26, height: 26)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Keep it awake only between these hours")
                        .font(.subheadline.weight(.medium))
                    Text(caption)
                        .hostCaption()
                }

                Spacer(minLength: 12)

                Toggle("", isOn: Binding(
                    get: { sleep.keepAwakeScheduleEnabled },
                    set: { sleep.setKeepAwakeSchedule(enabled: $0) }
                ))
                .hostSwitch()
            }

            if sleep.keepAwakeScheduleEnabled {
                HStack(spacing: 12) {
                    hourPicker("From", hour: sleep.keepAwakeStartHour) {
                        sleep.setKeepAwakeHours(start: $0, end: sleep.keepAwakeEndHour)
                    }
                    hourPicker("To", hour: sleep.keepAwakeEndHour) {
                        sleep.setKeepAwakeHours(start: sleep.keepAwakeStartHour, end: $0)
                    }
                    if sleep.keepAwakeEndHour < sleep.keepAwakeStartHour {
                        Text("overnight")
                            .font(.caption)
                            .foregroundStyle(HostPalette.muted)
                    }
                }
                .padding(.leading, 38)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private func hourPicker(
        _ label: String, hour: Int, set: @escaping @MainActor @Sendable (Int) -> Void
    ) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.caption)
                .foregroundStyle(HostPalette.muted)
            Picker("", selection: Binding(get: { hour }, set: set)) {
                ForEach(0..<24, id: \.self) { value in
                    Text(String(format: "%02d:00", value)).tag(value)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .controlSize(.small)
            .frame(width: 88)
        }
    }

    /// What the window does, and then what it cannot do.
    private var caption: String {
        guard sleep.keepAwakeScheduleEnabled else {
            return String(localized: "Off. The switches above keep this Mac awake all day and all night.")
        }
        let start = String(format: "%02d:00", sleep.keepAwakeStartHour)
        let end = String(format: "%02d:00", sleep.keepAwakeEndHour)
        let sentence = String(localized: "This Mac stays awake from \(start) to \(end), and sleeps the rest of the time unless you are connected to it.")
        if sleep.lidClose.isOn, sleep.lidClose.ruleInstalled != true {
            return sentence + String(localized: " The lid-close switch below needs its administrator rule before this can release it.")
        }
        return sentence
    }
}
