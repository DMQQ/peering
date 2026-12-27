import Foundation
import PeeringKit
import RemoteCore
import SwiftUI

extension SessionModel {

    // MARK: - Host naming

    static let hostNamesKey = "Peering.hostNames"
    static let customHostNamesKey = "Peering.customHostNames"

    func displayName(forHostID id: String) -> String? { customHostNames[id] ?? hostNames[id] }

    /// What a Mac is called anywhere it must have a name: the user's, the Mac's own, or a neutral one when neither is known.
    func macName(hostID: String) -> String {
        displayName(forHostID: hostID) ?? Self.unnamedMacName
    }

    static var unnamedMacName: String { String(localized: "A Mac") }

    /// What a screen shows for a Mac that may have been renamed: the user's name, else the Mac's own.
    func shownName(hostID: String?, fallback: String) -> String {
        hostID.flatMap { customHostNames[$0] } ?? fallback
    }

    func rename(hostID: String, to name: String) {
        Analytics.featureUsed(.macRenamed)
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            customHostNames.removeValue(forKey: hostID)
        } else {
            customHostNames[hostID] = trimmed
        }
        UserDefaults.standard.set(customHostNames, forKey: Self.customHostNamesKey)
        publishKnownMacs()
    }

    /// Pushed because the widget is a separate process that cannot ask; called from the four places that change the list.
    /// Most recently connected first, since the widget has room for a few.
    func publishKnownMacs() {
        let ordered = pairedHostIDs.sorted {
            (lastConnectedAt[$0] ?? .distantPast) > (lastConnectedAt[$1] ?? .distantPast)
        }
        let previous = Dictionary(SharedStore.knownMacs.map { ($0.id, $0) }) { first, _ in first }
        SharedStore.knownMacs = ordered.map {
            SharedStore.KnownMac(
                id: $0,
                name: macName(hostID: $0),
                lastConnected: lastConnectedAt[$0],
                reported: previous[$0]?.reported,
                reportedAt: previous[$0]?.reportedAt
            )
        }
        // The approvals widget names the Mac each chat runs on from this list.
        PeeringWidgetKind.reload(.macs, .macStatus, .approvals)
        WallpaperStore.shareSavedWithWidgets(hostIDs: pairedHostIDs)
    }

    /// A launch that puts the last Mac back, a widget or a link connects before any row has appeared to prepare its picture.
    func prepareRecentMacWallpaper() {
        guard let recent = RelayRemainingAskPolicy.macToAsk(paired: pairedHostIDs, lastConnected: lastConnectedAt) else { return }
        Task { await WallpaperStore.prepareAhead(hostID: recent) }
    }

    /// Stores what was learned about each Mac for the widget, publishing only when something changed.
    func report(_ states: [String: SharedStore.KnownMac.Reported], from source: SharedStore.KnownMac.ReportSource) {
        var macs = SharedStore.knownMacs
        var changed = false
        for index in macs.indices {
            guard let incoming = states[macs[index].id],
                  let next = SharedStore.KnownMac.merge(stored: macs[index].reported, incoming: incoming, from: source)
            else { continue }
            macs[index].reported = next
            macs[index].reportedAt = .now
            changed = true
        }
        guard changed else { return }
        SharedStore.knownMacs = macs
        PeeringWidgetKind.reload(.macs)
    }

    /// The name is written too, which makes "the Mac you used last" mean the one you were looking at.
    func publishOpenMacs() {
        SharedStore.connectedMacIDs = openSessions.compactMap(\.hostID)
        // A disconnected Mac stays the active session, and the widget reads this as In use.
        SharedStore.activeMacID = activeSession.flatMap { $0.isLive ? $0.hostID : nil }
        SharedStore.connectedSince = Dictionary(openSessions.compactMap { session in
            session.hostID.flatMap { id in session.sessionStartedAt.map { (id, $0) } }
        }) { first, _ in first }
        SharedStore.connectedPaths = Dictionary(openSessions.compactMap { session in
            session.hostID.flatMap { id in session.sessionPath.map { (id, $0.current.badge) } }
        }) { first, _ in first }
        if let session = activeSession, let actual = session.hostName {
            let name = shownName(hostID: session.hostID, fallback: actual)
            SharedStore.lastHostName = name
            LastMacStore().recordName(name)
        }
        PeeringWidgetKind.reload(.macs, .macStatus)
        AgentWidgetPublisher.shared.prune(keeping: Set(openSessions.compactMap { $0.hostID ?? $0.hostName ?? $0.id.uuidString }))
    }

    /// A crash or a jetsam kill never reaches ``LiveActivityShutdown``, so the store can still say a Mac is open with its clock running.
    /// Written from the sessions this run holds and not as blanks, so a dial that began before this is kept.
    func publishStateAtLaunch() {
        AgentWidgetPublisher.shared.discardChatsOfAnEarlierRun()
        publishOpenMacs()
    }
}
