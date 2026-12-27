import SwiftUI

struct AwaySwitchesOnboardingView: View {
    @Environment(HostModel.self) private var model
    let onContinue: () -> Void

    var body: some View {
        ZStack {
            HostPalette.backdrop.ignoresSafeArea()
            HostPalette.stageLight.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 30) {
                    header

                    reachableSwitch

                    VStack(alignment: .leading, spacing: 8) {
                        Text("After a restart")
                            .font(HostDisplayFont.display(17))
                            .tracking(-0.2)
                        Text("Peering has to be running to be reached. Open it at login if this Mac should be reachable after it restarts.")
                            .hostCaption()
                        LaunchAtLoginRow()
                            .hostPanel()
                            .padding(.top, 4)
                    }

                    Button("Continue", action: onContinue)
                        .buttonStyle(.hostPrimary)
                }
                .frame(maxWidth: 680)
                .padding(.horizontal, 36)
                .padding(.vertical, 44)
                .frame(maxWidth: .infinity)
            }
        }
        .frame(minWidth: 720, idealWidth: 900, minHeight: 560, idealHeight: 680)
    }

    private var reachableSwitch: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Keep this Mac reachable")
                    .font(.system(size: 14, weight: .semibold))
                Text("No idle sleep while it is plugged in. Lid, hours and daily wake are in Settings.")
                    .hostBody()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Toggle("Keep this Mac reachable", isOn: Binding(
                get: { model.sleepPrevention.preventLidCloseSleep },
                set: { model.sleepPrevention.setPreventLidCloseSleep($0) }
            ))
            .hostSwitch()
        }
        .padding(16)
        .hostPanel()
    }

    private var header: some View {
        VStack(spacing: 16) {
            StepProgressView(step: 2)

            VStack(spacing: 8) {
                Text("Leaving this Mac at home")
                    .font(HostDisplayFont.display(34))
                    .tracking(-1)
                    .multilineTextAlignment(.center)

                Text("Optional. You can change this any time in Settings.")
                    .hostBody()
            }
        }
    }
}

#Preview {
    AwaySwitchesOnboardingView(onContinue: {})
        .environment(HostModel())
}
