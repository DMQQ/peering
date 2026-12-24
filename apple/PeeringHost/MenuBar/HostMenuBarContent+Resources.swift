import PeeringKit
import SwiftUI

extension HostMenuBarContent {
    var resourcesRow: some View {
        let rates = model.resources.rates
        let memory = model.resources.memoryBytes
        return HStack(spacing: 0) {
            reading("CPU", rates.map(HostResourceSampler.cpuPercent) ?? "…")
            readingDivider
            reading(String(localized: "Memory"), memory > 0 ? HostResourceSampler.memoryText(memory) : "…")
            readingDivider
            reading(String(localized: "Sent"), rates.map { HostResourceSampler.networkText($0.bytesPerSecond) } ?? "…")
        }
        .padding(.vertical, 9)
        .hostPanel()
    }

    private var readingDivider: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.1))
            .frame(width: 1, height: 26)
    }

    private func reading(_ label: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.numericText())
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}
