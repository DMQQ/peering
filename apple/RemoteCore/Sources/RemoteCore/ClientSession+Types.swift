import CryptoKit
import Crypto
import Foundation
import Network
import Security
import os

extension ClientSession {
    public enum Phase: Sendable, Equatable {
        case idle
        case connecting
        case handshaking
        case confirming(code: String)
        case ready
        case failed(String)
        case disconnected

        public var holdsSession: Bool {
            switch self {
            case .connecting, .handshaking, .confirming, .ready: return true
            case .idle, .failed, .disconnected: return false
            }
        }
    }

    public struct DatagramCounts: Sendable, Equatable {
        public let received: Int
        public let fromPeer: Int
        public let refused: Int
        public let pictures: Int

        public init(received: Int, fromPeer: Int, refused: Int, pictures: Int) {
            self.received = received
            self.fromPeer = fromPeer
            self.refused = refused
            self.pictures = pictures
        }

        public var summary: String {
            "\(received) received, \(fromPeer) from the Mac, \(refused) unreadable, \(pictures) pictures"
        }
    }

    public enum Event: Sendable {
        case phase(Phase)
        case host(ServerHello)
        case catalog(CaptureCatalog)
        case video(VideoEvent)
        /// Round-trip time of a control ping in ms. Not the picture's: the control connection goes through the relay in every session.
        case latency(milliseconds: Double)

        /// The control channel has been quiet long enough that the picture on screen may be a frozen one, or has answered again. For the app to say so and stop taking input, ahead of the watchdog that ends the session.
        case linkStalled(Bool)

        /// Round-trip time on the lane the picture arrives on, in ms; absent when there is no datagram lane. `fromPeer` says which path answered.
        case pathLatency(milliseconds: Double, fromPeer: Bool)
        /// What the relay's datagram lane has carried, every couple of seconds while one is open.
        case datagramCounts(DatagramCounts)
        /// The share of the Mac's datagrams lost over the last couple of seconds, 0...1; absent while nothing is arriving.
        case datagramLoss(Double)
        case note(String)
        /// A standing condition on the Mac the user should see, or `nil`. Unlike ``note(_:)`` it stays up until the Mac says otherwise.
        case remoteNotice(NoticePayload?)
        /// What is on the host's pasteboard, on request or pushed when it changes. A payload because it may be a picture.
        case clipboard(ClipboardPayload)
        case textFocus(TextFocus)
        case fieldState(FieldState)
        case frontmostApp(FrontmostApp)
        /// The Mac's wallpaper as JPEG bytes, for the next connection's opening screen.
        case wallpaper(Data)
        case hostSettings(HostSettings)
        /// Someone on the Mac sent this file to the phone.
        case fileOffer(FileOffer)
        /// The Mac's pointer moved by a hand on the Mac, not by this client.
        case pointer(NormalizedPoint)
        case audio(AudioEvent)
        case terminal(TerminalEvent)
        case agent(AgentEvent)
        case relayQuotaExceeded
        /// What the relay says is left of today's allowance, sent as the relayed session is set up. Absent from older relays.
        case relayRemaining(seconds: UInt64)
        /// The user stopped hosting on the Mac. Sent just before the session fails, so the app
        /// can treat that failure as final rather than a drop to reconnect from.
        case hostStopped
        /// Which way the picture is now arriving, sent only when the direct path takes over or is given up; absence means the relay.
        case path(PathKind)
        /// The addresses the Mac announced it can be reached at besides the relay, `host:port` each.
        case hostAddresses([String])
        case directPath(DirectPath)
        /// How a move of a LAN session onto the relay ended, once per move.
        case handover(HandoverReport)
        /// quiche refused to validate a path the Mac had answered on, with this many of the Mac's connection ids left; once per session.
        case directProbeRefused(spareIDs: Int)
    }

    /// What the attempt at a path straight to the Mac has come to. Failures are reported, since a NAT dropping packets and a failed lookup need different fixes.
    public enum DirectPath: Sendable, Equatable {
        case notTried
        case noAddress
        case probing(peer: String)
        /// The relay named an address this end cannot open a socket to: it renders a v4-mapped source as `::ffff:a.b.c.d`, which `getaddrinfo` refuses for `AF_INET`. Folding the mapping away is the fix.
        case addressUnusable(peer: String)
        case open(peer: String)
        /// The attempt ran out of time and the session stays on the relay. See ``DirectPath/verdict()``.
        case gaveUp(GiveUpReason)

        public var summary: String {
            switch self {
            case .gaveUp(.relayHasNoAddress): return "The relay never learned where the Mac is, so there was nothing to knock on"
            case .gaveUp(.noAnswer(let peer)): return "Knocked on \(peer) for \(Int(Self.verdictAfter)) seconds with no answer: a NAT or firewall on one side is blocking it"
            case .notTried: return "Not tried"
            case .noAddress: return "The relay has not said where the Mac is"
            case .probing(let peer): return "Knocking on \(peer), nothing back yet"
            case .addressUnusable(let peer): return "The relay named \(peer), which this phone cannot use"
            case .open(let peer): return "Straight to \(peer)"
            }
        }
    }

    public enum GiveUpReason: Sendable, Equatable {
        /// The Mac never registered a datagram address with the relay, or it lapsed.
        case relayHasNoAddress
        /// Both ends had an address and neither heard the other: the usual shape of a symmetric NAT, a carrier-grade NAT or a firewall that drops unsolicited UDP.
        case noAnswer(peer: String)
    }

    public enum VideoEvent: Sendable {
        case connecting
        case config(VideoStreamConfig)
        case frame(EncodedVideoFrame)
        case ended(String)
        case transport(VideoTransport)
    }

    public enum AudioEvent: Sendable {
        case config(AudioStreamConfig)
        case frame(EncodedAudioFrame)
    }

    public enum Target: Sendable {
        case discovered(DiscoveredHost)
        case address(host: String, port: UInt16)
        /// A previously paired Mac reached through `peeringd` by stable device ID, with the entitlement (see ``RelayEntitlement``).
        case relay(hostID: String, name: String, entitlement: RelayEntitlement)

        /// A Mac never paired with, dialled by an ID typed or scanned. A separate case because the difference is a permission: ``relay(hostID:name:entitlement:)`` is refused with no stored pin. The ID is an address, not a credential; authentication is still the six digits.
        case relayPairing(hostID: String, name: String, entitlement: RelayEntitlement)

        /// A paired Mac dialled straight at its Tailscale address, no relay, with its pin required. The address is one the Mac announced in an earlier session.
        case tailnet(hostID: String, name: String, host: String, port: UInt16)

        public var displayName: String {
            switch self {
            case .discovered(let host): return host.name
            case .address(let host, let port): return "\(host):\(port)"
            case .relay(_, let name, _), .relayPairing(_, let name, _), .tailnet(_, let name, _, _): return name
            }
        }

        /// The Mac's device ID for targets that name one, `nil` for a literal address. The reconnect ladder reads it to tell whether it is redialling the same Mac.
        public var hostID: String? {
            switch self {
            case .discovered(let host): return host.id
            case .relay(let hostID, _, _), .relayPairing(let hostID, _, _), .tailnet(let hostID, _, _, _): return hostID
            case .address: return nil
            }
        }

        /// The path a session dialled this way is on before anything moves it.
        var pathKind: PathKind {
            switch self {
            case .discovered: return .lan
            case .relay, .relayPairing: return .relay
            case .tailnet: return .tailnet
            case .address(let host, _): return AddressScope.isInTailnetRange(host) ? .tailnet : .punched
            }
        }

        /// A relayed dial asks the relay for a tunnel before it opens a socket; the others open the socket directly.
        var startingStage: ConnectStage {
            switch self {
            case .relay, .relayPairing: return .resolving
            case .discovered, .address, .tailnet: return .connecting
            }
        }

        /// Whether a datagram lane exists for this target, which is where the streams earn their keep.
        var usesRelayLane: Bool {
            switch self {
            case .relay, .relayPairing: return true
            case .discovered, .address, .tailnet: return false
            }
        }

        var isFirstPairing: Bool {
            if case .relayPairing = self { return true }
            return false
        }
    }

    /// Why a session failed, from a closed set: ``Phase/failed(_:)`` carries a sentence that can name a Mac or an address, which analytics must never see.
    public enum FailureReason: String, Sendable, Equatable, CaseIterable {
        case busy, anotherDevice, protocolMismatch, pinMismatch, noPinOnFile, hostIDMismatch, identity
        case handshake, pairingRefused, pairingNotSaved, pinsUnreadable
        case timedOut, hostClosed, refused, transport, relay
        case hostReportedError, unresponsive, unresponsiveAfterCheck, videoLost, other

        init(_ error: Error) {
            switch error {
            case let failure as Failure: self = failure.reason
            case let failure as ClientConnection.Failure: self = FailureReason(failure)
            case is RelaySignallingError: self = .relay
            default: self = .other
            }
        }

        init(_ failure: ClientConnection.Failure) {
            switch failure {
            case .timedOut: self = .timedOut
            case .hostClosed: self = .hostClosed
            case .refused: self = .refused
            case .invalidPort, .cancelled, .transport, .network, .malformed: self = .transport
            }
        }
    }

    public enum Failure: LocalizedError, Sendable {
        case busy
        /// Another phone is using this Mac and the Mac turned this one away. Told apart from a refusal so the app can offer to take over.
        case anotherDeviceConnected
        case protocolMismatch(client: UInt16, host: UInt16)
        case commitmentMismatch
        case noServerKey
        /// The Mac answered and is not the one this device paired with: an impostor, or a Mac reset and paired again.
        case pinMismatch(hostID: String)
        /// Dialled by device ID with nothing in the pin store. Not ``pinMismatch``: there was no key to compare.
        case noPinOnFile(hostID: String)
        /// The Keychain could not be read, so whether a pin exists is unknown. Not ``noPinOnFile``: the user has nothing to pair again.
        case pinsUnreadable
        /// The TLS connection came up and the Mac then said nothing, or stopped partway through the handshake.
        case handshakeTimedOut
        /// The Mac that answered through the relay is not the one whose ID was dialled. A routing check only: authentication is the code comparison.
        case hostIDMismatch(dialled: String, answered: String)
        case unexpected(MessageKind, expected: String)
        case identity(String)

        /// What to say about a network error: for an `NWError`, `localizedDescription` is `Network.NWError error 60`, not a sentence. The table is ``NetworkFailureText``.
        static func describe(_ error: Error) -> String {
            NetworkFailureText.describe(error)
        }

        var reason: FailureReason {
            switch self {
            case .busy: return .busy
            case .anotherDeviceConnected: return .anotherDevice
            case .protocolMismatch: return .protocolMismatch
            case .pinMismatch: return .pinMismatch
            case .noPinOnFile: return .noPinOnFile
            case .pinsUnreadable: return .pinsUnreadable
            case .handshakeTimedOut: return .timedOut
            case .hostIDMismatch: return .hostIDMismatch
            case .identity: return .identity
            case .commitmentMismatch, .noServerKey, .unexpected: return .handshake
            }
        }

        public var errorDescription: String? {
            switch self {
            case .busy:
                return "This session is already connecting or connected."
            case .anotherDeviceConnected:
                return "Another device is already connected to this Mac."
            case .protocolMismatch(let client, let host):
                return "This Mac speaks protocol v\(host) and this app speaks v\(client). Update whichever is older."
            case .commitmentMismatch:
                // Reached only when a peer changed its contribution after seeing ours.
                return "The Mac's pairing reveal did not match its commitment."
            case .noServerKey:
                return "The Mac's certificate did not expose a public key, so it cannot be pinned."
            case .pinMismatch(let hostID):
                // The advice is part of the sentence rather than a second screen: the only way
                // forward is to forget this Mac and pair again. "pinned" is the word
                // ``HostPickerView`` looks for to give this its own title.
                return "Something at this address is not the Mac you paired with (\(hostID)). Its key does not match the key this iPhone pinned for it. If the Mac was reset, forget it here and pair again."
            case .noPinOnFile(let hostID):
                return "This iPhone has no pairing on file for that Mac (\(hostID)). The Mac still trusts this iPhone, so it will not ask to pair again: on the Mac, open Devices and forget this iPhone, then pair again."
            case .handshakeTimedOut:
                return "The Mac connected but did not finish setting up the session. Check that it is awake and try again."
            case .pinsUnreadable:
                return "This iPhone could not read its saved pairings from the Keychain. Unlock the iPhone and try again. Nothing was changed."
            case .hostIDMismatch(let dialled, let answered):
                return "A different Mac answered: \(answered), not \(dialled). Check that the code you scanned or typed came from the Mac you meant."
            case .unexpected(let kind, let expected):
                return "Expected \(expected) from the Mac, got \(kind)."
            case .identity(let detail):
                return "This device's identity could not be loaded: \(detail)"
            }
        }
    }
}
