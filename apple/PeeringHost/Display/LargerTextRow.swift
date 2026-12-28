import PeeringKit
import SwiftUI

struct LargerTextRow: View {
    @Environment(HostModel.self) private var model
    @AppStorage(HostDefaults.Key.largerTextWhileStreaming) private var isOn = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "textformat.size")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(isOn ? HostPalette.ink : HostPalette.muted)
                .frame(width: 26, height: 26)

            VStack(alignment: .leading, spacing: 2) {
                Text("Larger text while streaming")
                    .font(.subheadline.weight(.medium))
                Text("While an iPhone is connected, this Mac's screen is drawn larger, as with Larger Text in Displays settings, so text stays readable on the phone. The Mac's own screen changes too, and goes back when the last phone disconnects.")
                    .hostCaption()
            }

            Spacer(minLength: 12)

            Toggle("", isOn: $isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .tint(HostPalette.accent)
                .onChange(of: isOn) { _, _ in model.updateLargerText() }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }
}
