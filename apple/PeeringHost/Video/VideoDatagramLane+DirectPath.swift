import Foundation
import PeeringKit
import RemoteCore
import os

private let videoLog = Logger(subsystem: "pl.dmq.peering.host", category: "video")

extension VideoDatagramLane {
    /// Asks the relay where the client is, and then keeps knocking on its door.
    func beginDirectPath() {
        let task = Task { [weak self] in
            guard let self else { return }
            let relay = self.relay
            let lookup = RelayPeerLookup(url: ProtocolInfo.relaySignallingURL)

            // Fast while the path can still open, then slow to recover a mapping that expired.
            var schedule = DirectPathSchedule()
            while !Task.isCancelled {
                // Not while the path is live: a client behind an address-dependent NAT answers from another address than the one the relay saw.
                if schedule.asksRelayForPeerAddress, !socket.pathIsLive {
                    do {
                        if let address = try await lookup.address(videoToken: relay.videoToken) {
                            self.clearDiscoveryFailure()
                            let peer = "\(address.host):\(address.port)"
                            do {
                                try socket.setDirectPeer(host: address.host, port: address.port)
                                self.note(.probing(peer: peer))
                            } catch {
                                if self.note(.addressUnusable(peer: peer)) {
                                    videoLog.error("the client is at \(peer, privacy: .public), which this Mac cannot address: \(error.localizedDescription, privacy: .public)")
                                }
                            }
                        } else {
                            // The ordinary first answer: the relay learns the client's address only from its first datagram.
                            self.note(.noAddress)
                        }
                    } catch {
                        self.noteDiscoveryFailure(error)
                    }
                }

                let probe = seal(kind: .directProbe, payload: Data())
                if !probe.isEmpty { socket.sendDirect(probe) { _ in } }
                self.announceCandidates()
                schedule.probeSent()
                if schedule.verdictIsDue(now: .now) {
                    self.note(self.lock.withLock { self.probeStatus }.verdict())
                }
                try? await Task.sleep(for: schedule.intervalToNextProbe)
            }
            await lookup.close()
        }
        let previous = lock.withLock { () -> Task<Void, Never>? in
            guard !stopped else {
                task.cancel()
                return nil
            }
            let previous = probeTask
            probeTask = task
            return previous
        }
        previous?.cancel()
    }

    /// Whether this outcome is news, recording it if it is.
    func record(_ outcome: ClientSession.DirectPath) -> Bool {
        lock.withLock {
            guard let next = probeStatus.updated(with: outcome) else { return false }
            probeStatus = next
            return true
        }
    }

    @discardableResult
    func note(_ outcome: ClientSession.DirectPath) -> Bool {
        guard record(outcome) else { return false }
        videoLog.notice("direct path: \(Self.sentence(for: outcome), privacy: .public)")
        return true
    }

    private static func sentence(for outcome: ClientSession.DirectPath) -> String {
        switch outcome {
        case .notTried: return "Not tried"
        case .noAddress: return "The relay has not said where the client is"
        case .probing(let peer): return "Knocking on \(peer), nothing back yet"
        case .addressUnusable(let peer): return "The relay named \(peer), which this Mac cannot use"
        case .open(let peer): return "Straight to \(peer)"
        case .gaveUp(.relayHasNoAddress): return "The relay never learned where the client is"
        case .gaveUp(.noAnswer(let peer)): return "Knocked on \(peer) for \(Int(ClientSession.DirectPath.verdictAfter)) seconds with no answer: a NAT or firewall on one side is blocking it"
        }
    }

    private func clearDiscoveryFailure() {
        lock.withLock { discoveryFailure = nil }
    }

    /// Says a discovery that threw, once rather than on every re-ask.
    private func noteDiscoveryFailure(_ error: Error) {
        let line = error.localizedDescription
        let changed = lock.withLock { () -> Bool in
            guard discoveryFailure != line else { return false }
            discoveryFailure = line
            return true
        }
        guard changed else { return }
        videoLog.error("the relay could not be asked where the client is: \(line, privacy: .public)")
    }
}
