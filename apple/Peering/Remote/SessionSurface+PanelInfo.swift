import PeeringKit
import SwiftUI

extension SessionSurface {
    /// The open pill's figures as a row of tiles in the same grid as the controls below. Erased for the same
    /// stack-depth reason as the tiles.
    var panelInfoTiles: AnyView {
        let latency = model.perceivedLatencyMilliseconds.flatMap { $0.isFinite && $0 >= 0 ? Int($0.rounded()) : nil }
        let kbps = max(0, model.videoKilobitsPerSecond)
        let bitrate = kbps >= 1000
            ? (value: (kbps / 1000).formatted(.number.precision(.fractionLength(1))), unit: "Mbps")
            : (value: "\(Int(kbps.rounded()))", unit: "kbps")
        return AnyView(
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                infoTile(model.sessionPath?.chipTitle ?? "None", systemImage: "point.3.connected.trianglepath.dotted", caption: String(localized: "Connection"))
                infoTile(latency.map { "\($0) ms" } ?? "-", systemImage: "stopwatch", caption: String(localized: "Ping"))
                infoTile("\(Int(max(0, model.videoFramesPerSecond).rounded())) fps", systemImage: "film.stack", caption: "fps")
                infoTile("\(bitrate.value) \(bitrate.unit)", systemImage: "arrow.down.circle", caption: bitrate.unit)
            }
        )
    }

    /// The control tiles' label without their glass: these are readings, not buttons, so nothing suggests a press.
    private func infoTile(_ value: String, systemImage: String, caption: String) -> some View {
        PanelTileLabel(title: value, systemImage: systemImage, isVerbatim: true)
            .monospacedDigit()
            .foregroundStyle(.white.opacity(0.85))
            .frame(maxWidth: .infinity, minHeight: 56)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "\(caption), \(value)"))
    }
}
