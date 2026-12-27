import Foundation
import RemoteCore
import SwiftUI

/// Wakes the Mac again when the window opens.
struct WakeScheduleRow: View {
    @Environment(HostModel.self) private var model
    private var wake: DailyWake { model.sleepPrevention.dailyWake }

    @State private var asksAboutReplacing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: "alarm")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(
                        wake.hour != nil ? HostPalette.ink : HostPalette.muted
                    )
                    .frame(width: 26, height: 26)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Wake it up every day")
                        .font(.subheadline.weight(.medium))
                    Text(caption)
                        .hostCaption()
                }

                Spacer(minLength: 12)

                if wake.isBusy {
                    ProgressView()
                        .controlSize(.small)
                        .frame(width: 26)
                } else {
                    Toggle("", isOn: Binding(
                        get: { wake.hour != nil },
                        set: apply
                    ))
                    .hostSwitch()
                }
            }

            if let hour = wake.hour {
                HStack(spacing: 6) {
                    Text("Wake at")
                        .font(.caption)
                        .foregroundStyle(HostPalette.muted)
                    Picker("", selection: Binding(
                        get: { hour },
                        set: { chosen in Task { await wake.set(hour: chosen) } }
                    )) {
                        ForEach(0..<24, id: \.self) { value in
                            Text(String(format: "%02d:00", value)).tag(value)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .controlSize(.small)
                    .frame(width: 88)
                }
                .padding(.leading, 38)
            }

            if let failure = wake.failure {
                Text(failure)
                    .hostCaption(HostPalette.danger)
                    .padding(.leading, 38)
            }

            // **The reading that defeats everything else in this pane.** A Mac told never to
            // idle-sleep does not sleep when the last assertion lets go, so the schedule would run,
            // report success, and change nothing anybody could see. It is not Peering's setting and
            // Peering does not undo it, which is exactly why it has to be said out loud.
            if wake.idleSleepMinutes == 0 {
                Text("This Mac is set never to sleep on its own. That is a system setting rather than one of the switches here (Energy Saver, \"Prevent automatic sleeping when the display is off\"), and while it is on, nothing in this app can let this Mac sleep.")
                    .font(.caption)
                    .foregroundStyle(HostPalette.caution)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 38)
            }

            if !wake.otherScheduledEvents.isEmpty {
                Text("Already scheduled on this Mac: \(wake.otherScheduledEvents.joined(separator: " · "))")
                    .hostCaption()
                    .padding(.leading, 38)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .task { await wake.refreshPowerReadings() }
        .alert("Replace what is already scheduled?", isPresented: $asksAboutReplacing) {
            Button("Replace it") {
                Task { await wake.set(hour: model.sleepPrevention.keepAwakeStartHour) }
            }
            Button("Leave it alone", role: .cancel) {}
        } message: {
            Text("""
                macOS allows one repeating power schedule, and this Mac already has one:

                \(wake.otherScheduledEvents.joined(separator: "\n"))

                Turning this on replaces it.
                """)
        }
    }

    private func apply(_ on: Bool) {
        guard on else {
            Task { await wake.set(hour: nil) }
            return
        }
        // One repeating pair is all `pmset` holds, so this replaces whatever is there. Asked
        // rather than done, because overwriting somebody's own schedule without saying so is the
        // kind of thing that is only discovered later.
        guard wake.otherScheduledEvents.isEmpty else {
            asksAboutReplacing = true
            return
        }
        Task { await wake.set(hour: model.sleepPrevention.keepAwakeStartHour) }
    }

    private var caption: String {
        guard let hour = wake.hour else {
            return String(localized: "Off. Once this Mac has slept, nothing can reach it until something wakes it, and nothing here will.")
        }
        return String(localized: "macOS wakes this Mac at \(String(format: "%02d:00", hour)) every day. It works with nothing running and nothing on the network. On battery it may not fire.")
    }
}
