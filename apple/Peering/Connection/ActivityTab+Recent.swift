import PeeringKit
import RemoteCore
import SSHCore
import SwiftUI

extension ActivityTab {
    // MARK: Recent connections

    var recentConnectionsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Controls.sectionLabel(String(localized: "Recent connections"), systemImage: "clock.arrow.circlepath")

            if recent.isEmpty {
                Text("Nothing yet. Pair with a Mac, or add a server in the Servers tab, and what you connect to appears here.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 4)
            } else {
                if !model.sessionHistory.isEmpty {
                    recentSessionSummary
                    Controls.divider
                }
                VStack(spacing: 8) {
                    ForEach(recent) { item in
                        recentItemRow(item)
                    }
                }
            }
        }
        .cardSurface()
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Totals over the bounded remote-desktop history; shells carry no video-byte count, so they stay out of these figures.
    private var recentSessionSummary: some View {
        let summary = model.recentSessionSummary
        return HStack(spacing: 0) {
            recentSummaryValue(String(localized: "Sessions"), "\(summary.sessionCount)")
            recentSummaryValue(String(localized: "Connected"), RelayTime.label(summary.connectedSeconds))
            recentSummaryValue(String(localized: "Video"), bytesLabel(summary.videoBytes))
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            String(localized: "Latest \(summary.sessionCount) Mac sessions, ")
            + String(localized: "\(RelayTime.label(summary.connectedSeconds)) connected, ")
            + String(localized: "\(bytesLabel(summary.videoBytes)) video received")
        )
    }

    private func recentSummaryValue(_ label: String, _ value: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity)
    }

    private var recent: [RecentConnection] {
        let macs = model.sessionHistory.map(RecentConnection.mac)
        let shells = servers.history.map(RecentConnection.shell)
        return Array((macs + shells).sorted { $0.startedAt > $1.startedAt }.prefix(20))
    }

    @ViewBuilder
    private func recentItemRow(_ item: RecentConnection) -> some View {
        switch item {
        case .mac(let session):
            NavigationLink {
                SessionHistoryDetail(session: session)
            } label: {
                recentRow(
                    symbol: "macbook",
                    name: model.shownName(hostID: session.hostID, fallback: session.hostName),
                    detail: "\(session.path.name) · \(durationLabel(session.duration)) · \(bytesLabel(session.videoBytesReceived))",
                    startedAt: session.startedAt,
                    navigates: true
                )
            }
            .buttonStyle(.plain)

        case .shell(let record):
            // Only when the server still exists: a log entry outlives its machine, but a tap on one has nowhere to go.
            if let host = servers.hosts.first(where: { $0.id == record.hostID }) {
                Button { servers.requestOpen(host) } label: {
                    recentRow(
                        symbol: "server.rack",
                        name: record.name,
                        detail: shellDetail(record),
                        startedAt: record.startedAt
                    )
                }
                .buttonStyle(.plain)
            } else {
                recentRow(
                    symbol: "server.rack",
                    name: record.name,
                    detail: shellDetail(record),
                    startedAt: record.startedAt
                )
            }
        }
    }

    /// A failure leads with the reason: for a connection that never opened the duration is just time to fail.
    private func shellDetail(_ record: SSHConnectionRecord) -> String {
        if let reason = record.outcome.reason {
            return String(localized: "Failed · \(reason)")
        }
        return String(localized: "\(durationLabel(record.duration)) · Connected")
    }

    /// The chevron is a parameter because this row is three things: a Mac session pushes to its detail, a server shell is opened (an action), and a removed server does nothing. A chevron claims what a tap does.
    private func recentRow(
        symbol: String,
        name: String,
        detail: String,
        startedAt: Date,
        navigates: Bool = false
    ) -> some View {
        HStack(spacing: 12) {
            IconTile(symbol: symbol)

            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            VStack(alignment: .trailing, spacing: 4) {
                Text(RelativeDateTimeFormatter().localizedString(for: startedAt, relativeTo: Date()))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                if navigates {
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .rowSurface()
    }

    private func bytesLabel(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    private func durationLabel(_ duration: TimeInterval) -> String {
        spokenSeconds(duration)
    }
}
