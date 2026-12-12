import PeeringKit
import SwiftUI

extension SessionSurface {
    /// The open pill's facts, one per row so each can be read at a glance. Erased for the same stack-depth reason as the tiles.
    var panelInfoRows: AnyView {
        let network = SessionStatsReadout.line(
            showsPing: true,
            showsVideo: true,
            latencyMilliseconds: model.perceivedLatencyMilliseconds,
            framesPerSecond: model.videoFramesPerSecond,
            kilobitsPerSecond: model.videoKilobitsPerSecond
        )
        return AnyView(
            VStack(spacing: 4) {
                infoRow(String(localized: "Connection"), value: model.sessionPath?.chipTitle ?? "None")
                infoRow(String(localized: "Network"), value: network ?? "-", monospaced: true)
                if let screen = model.activeSourceTitle {
                    infoRow(String(localized: "Screen"), value: screen)
                }
            }
            .padding(.leading, 15)
        )
    }

    private func infoRow(_ title: String, value: String, monospaced: Bool = false) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.footnote)
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(verbatim: value)
                .font(monospaced ? .footnote.weight(.medium).monospacedDigit() : .footnote.weight(.medium))
                .foregroundStyle(.white)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .frame(height: 20)
        .accessibilityElement(children: .combine)
    }
}
