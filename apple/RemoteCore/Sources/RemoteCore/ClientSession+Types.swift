import CryptoKit
import Crypto
import Foundation
import Network
import Security
import os

extension ClientSession {
    // The names these four had while they were nested here, for the call sites not yet moved to the top-level ones.
    public typealias Phase = SessionPhase
    public typealias DirectPath = RemoteCore.DirectPath
    public typealias Target = ConnectTarget
    public typealias Failure = SessionFailure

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

        /// Never sent, any of the three: they describe a datagram lane beside the connection, and there is none. Kept because the app switches on them.
        case pathLatency(milliseconds: Double, fromPeer: Bool)
        case datagramCounts(DatagramCounts)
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

    public enum VideoEvent: Sendable {
        case connecting
        case config(VideoStreamConfig)
        case frame(EncodedVideoFrame)
        case ended(String)
        /// Never sent: the picture has one way to arrive. Kept because the app switches on it.
        case transport(VideoTransport)
    }

    public enum AudioEvent: Sendable {
        case config(AudioStreamConfig)
        case frame(EncodedAudioFrame)
    }

    /// Why a session failed, from a closed set: ``SessionPhase/failed(_:)`` carries a sentence that can name a Mac or an address, which analytics must never see.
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
    }
}
