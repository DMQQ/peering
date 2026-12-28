import Foundation
import os

private let wireLog = Logger(subsystem: "pl.dmq.peering", category: "wire")

/// Something a newer peer sent that this build stepped over.
public enum WireSkip: Hashable, Sendable {
    case frameKind(UInt8)
    case value(UnknownWireValue, in: MessageKind)
}

/// Which skips a session has already written a line for, so a peer that repeats one costs one line. Held under its owner's lock or queue.
public struct WireSkipLog {
    /// Past this many different ones nothing more is remembered or written: the names are a peer's to invent.
    private static let limit = 64
    private var seen: Set<WireSkip> = []

    public init() {}

    /// The ones not met before on this session. Hand them to ``write(_:)`` once the owner's lock is released.
    public mutating func firstSightings(in skips: [WireSkip]) -> [WireSkip] {
        skips.filter { seen.count < Self.limit && seen.insert($0).inserted }
    }

    public static func write(_ skips: [WireSkip]) {
        for skip in skips {
            switch skip {
            case .frameKind(let raw):
                wireLog.debug("skipping frames of kind \(raw, privacy: .public), which this build has no name for")
            case .value(let unknown, let kind):
                wireLog.debug("skipping \(String(describing: kind), privacy: .public) messages with \(unknown.type, privacy: .public) \(unknown.value, privacy: .public), which this build has no name for")
            }
        }
    }
}
