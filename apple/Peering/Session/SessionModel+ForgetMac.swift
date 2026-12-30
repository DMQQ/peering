import Foundation
import os
import PeeringKit
import RemoteCore

private let forgetLog = Logger(subsystem: "pl.dmq.peering", category: "forget-mac")

extension SessionModel {
    /// Unpairs a Mac at both ends: it is asked to forget this phone, now or when it is next on this network, and everything kept here about it goes.
    func forget(hostID: String) {
        Analytics.featureUsed(.macForgotten)
        let name = macName(hostID: hostID)
        let publicKey = pins.pin(for: hostID)
        let open = sessions.filter { $0.hostID == hostID }
        let wire = open.first { $0.phase == .ready }?.wire
        for session in open { endSession(session.id, unpairing: true) }
        pins.remove(hostID: hostID)
        if let publicKey { owedUnpairs.owe(hostID, publicKey: publicKey) }
        if let wire {
            unpairsUnderWay[hostID] = wire
            wire.disconnectAfterUnpairing { [weak self] outcome in
                Task { @MainActor in self?.unpairFinished(hostID: hostID, outcome: outcome) }
            }
        }
        eraseRecords(of: hostID)
        deliverOwedUnpairs()
        append(note: String(localized: "Forgot \(name)."))
    }

    /// The Mac proved it is the one pinned here and asks for a code, so it was told to forget this phone.
    func macForgotThisPhone(hostID: String) {
        guard pins.hostIDs.contains(hostID) else { return }
        forgetLog.notice("a paired Mac no longer knows this phone; erasing what was kept about it")
        let name = hostNames[hostID]
        pins.remove(hostID: hostID)
        eraseRecords(of: hostID)
        // The pairing on screen goes on under the Mac's name.
        hostNames[hostID] = name
    }

    /// Takes away what an earlier forget left behind. See ``MacRecords/leftBehind(known:paired:inUse:)``.
    func eraseMacsLeftBehind() {
        let known = Set(hostNames.keys).union(customHostNames.keys).union(lastConnectedAt.keys)
            .union(hostMACAddresses.keys).union(sessionHistory.compactMap(\.hostID))
        let paired = pins.isUnreadable ? nil : Set(pairedHostIDs)
        let gone = MacRecords.leftBehind(known: known, paired: paired, inUse: Set(sessions.compactMap(\.hostID)))
        for hostID in gone { eraseRecords(of: hostID) }
    }

    private func eraseRecords(of hostID: String) {
        let names = Set([hostNames[hostID], customHostNames[hostID]].compactMap(\.self))
        let sharedNames = Set(pins.hostIDs.flatMap { [hostNames[$0], customHostNames[$0]] }.compactMap(\.self))
        // The widget lists the routines of the Mac used last.
        if LastMacStore().lastMac?.hostID == hostID { SharedStore.routines = [] }
        MacRecords.erase(hostID: hostID, names: names, sharedNames: sharedNames)
        // The copy held here would otherwise write the Mac back with its next change.
        hostPictures.forget(hostID)
        PushForgetDebtStore.shared.clear(hostID)
        forgetMacPassword(hostID: hostID)
        WallpaperStore.remove(hostID: hostID)

        lastLANHosts[hostID] = nil
        sessionHistory.removeAll { $0.hostID == hostID }
        SessionHistoryStore.save(sessionHistory)
        hostMACAddresses[hostID] = nil
        PhoneSlots.hostMACAddresses().saveOrLog(hostMACAddresses)
        lastConnectedAt[hostID] = nil
        PhoneSlots.hostLastConnectedAt().saveOrLog(lastConnectedAt)
        customHostNames[hostID] = nil
        PhoneSlots.customHostNames().saveOrLog(customHostNames)
        hostNames[hostID] = nil
        UserDefaults.standard.set(hostNames, forKey: Self.hostNamesKey)

        if let widgetName = SharedStore.lastHostName, names.subtracting(sharedNames).contains(widgetName) { SharedStore.lastHostName = nil }
        SharedStore.agentChats.removeAll { $0.hostID == hostID }
        reloadPairedHostIDs()
        publishKnownMacs()
        publishOpenMacs()
        PeeringWidgetKind.reload(.agents, .routines)
    }

    /// Dials each forgotten Mac that is on this network to tell it. Never over the relay: that spends the person's relay time on a Mac they no longer have.
    func deliverOwedUnpairs() {
        guard let identity, identityFailure == nil, deviceIDIsRead() else { return }
        let now = Date()
        let nearby = Set(hosts.map(\.id))
        let busy = Set(unpairsUnderWay.keys).union(sessions.filter(\.isLive).compactMap(\.hostID))
        for hostID in owedUnpairs.due(nearby: nearby, underWay: busy, lastAttempts: unpairAttempts, now: now) {
            guard let publicKey = owedUnpairs.keys[hostID], let host = hosts.first(where: { $0.id == hostID }) else { continue }
            unpairAttempts[hostID] = now
            let session = ClientSession(
                identity: identity, clientID: device.id, clientName: device.name,
                pins: .holding(hostID: hostID, publicKey: publicKey), onEvent: { _ in }
            )
            unpairsUnderWay[hostID] = session
            Task {
                let outcome = await session.forgetPushTokenQuietly(on: .discovered(host), unpairing: true, timeout: Self.standardConnectTimeout)
                unpairFinished(hostID: hostID, outcome: outcome)
            }
        }
    }

    private func unpairFinished(hostID: String, outcome: PushTokenForgetOutcome) {
        forgetLog.notice("telling a forgotten Mac: \(String(describing: outcome), privacy: .public)")
        // Nil when the person dialled the Mac again meanwhile.
        guard unpairsUnderWay.removeValue(forKey: hostID) != nil else { return }
        if outcome == .told { owedUnpairs.clear(hostID) }
    }

    /// Before a dial to a Mac that was forgotten: told now, it would drop the pairing the person is about to make. The debt itself goes only once they have paired.
    func pauseOwedUnpair(hostID: String) {
        unpairsUnderWay.removeValue(forKey: hostID)?.disconnect()
    }
}
