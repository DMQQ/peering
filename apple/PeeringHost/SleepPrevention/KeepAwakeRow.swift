import Foundation
import RemoteCore
import SwiftUI

/// The row for "keep this Mac awake": one power assertion, held for as long as the host runs.
struct KeepAwakeRow: View {
    @Environment(HostModel.self) private var model
    private var sleep: SleepPreventionController { model.sleepPrevention }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "moon.zzz")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(sleep.preventLidCloseSleep ? HostPalette.ink : HostPalette.muted)
                .frame(width: 26, height: 26)

            VStack(alignment: .leading, spacing: 2) {
                Text("Keep Mac awake")
                    .font(.subheadline.weight(.medium))
                Text("No idle or display sleep while plugged in. Lifted when Peering quits.")
                    .hostCaption()

                // **The line that says the switch is on and nothing is happening.** Without it the
                // only way to find out whether this Mac is being held was to guess, which is what a
                // switch reading "on" over a sleeping Mac invites. See
                // ``SleepPreventionController/keepAwakeWithheldExplanation``.
                Text(sleep.powerStatusText)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(HostPalette.muted)

                Toggle(isOn: Binding(
                    get: { sleep.keepAwakeOnBattery },
                    set: { sleep.setKeepAwakeOnBattery($0) }
                )) {
                    Text("Also keep awake on battery")
                        .font(.caption)
                }
                .toggleStyle(.checkbox)

                if let withheld = sleep.keepAwakeWithheldExplanation {
                    Text(withheld)
                        .font(.caption)
                        .foregroundStyle(HostPalette.caution)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 12)

            Toggle("", isOn: Binding(
                get: { sleep.preventLidCloseSleep },
                set: { sleep.setPreventLidCloseSleep($0) }
            ))
            .hostSwitch()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }
}
