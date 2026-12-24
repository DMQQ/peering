import SwiftUI

/// Where setup stands: permissions, staying reachable, pairing.
struct StepProgressView: View {
    let step: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(1...3, id: \.self) { index in
                Capsule()
                    .fill(index <= step ? HostPalette.accent : HostPalette.raised)
                    .frame(width: 34, height: 4)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Step \(step) of 3")
    }
}
