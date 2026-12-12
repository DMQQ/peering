import PeeringKit
import SwiftUI

/// Its own view so the figures, which change twice a second, redraw only these tiles: read from ``SessionSurface`` they
/// recomputed the whole session screen on every poll.
struct PanelInfoTiles: View {
    @Environment(SessionModel.self) private var model

    var body: some View {
        let latency = model.perceivedLatencyMilliseconds.flatMap { $0.isFinite && $0 >= 0 ? Int($0.rounded()) : nil }
        let kbps = max(0, model.videoKilobitsPerSecond)
        let bitrate = kbps >= 1000
            ? (value: (kbps / 1000).formatted(.number.precision(.fractionLength(1))), unit: "Mbps")
            : (value: "\(Int(kbps.rounded()))", unit: "kbps")
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
            infoTile(model.sessionPath?.chipTitle ?? "None", systemImage: "point.3.connected.trianglepath.dotted", caption: String(localized: "Connection"))
            infoTile(latency.map { "\($0) ms" } ?? "-", systemImage: "stopwatch", caption: String(localized: "Ping"))
            infoTile("\(Int(max(0, model.videoFramesPerSecond).rounded())) fps", systemImage: "film.stack", caption: "fps")
            infoTile("\(bitrate.value) \(bitrate.unit)", systemImage: "arrow.down.circle", caption: bitrate.unit)
        }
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

/// The closed pill's opt-in figures, split out for the same reason as ``PanelInfoTiles``.
struct PillStatsReadout: View {
    @Environment(SessionModel.self) private var model
    let showsPing: Bool
    let showsVideo: Bool

    var body: some View {
        if let line = SessionStatsReadout.line(
            showsPing: showsPing,
            showsVideo: showsVideo,
            latencyMilliseconds: model.perceivedLatencyMilliseconds,
            framesPerSecond: model.videoFramesPerSecond,
            kilobitsPerSecond: model.videoKilobitsPerSecond
        ) {
            Text(line)
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .fixedSize()
                .layoutPriority(1)
        }
    }
}
