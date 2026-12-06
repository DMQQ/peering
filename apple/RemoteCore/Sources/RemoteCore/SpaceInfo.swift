import CoreGraphics
import Foundation

/// Every display's desktops, as reported by the private CGS API. Populated on a best-effort basis: a
/// host that cannot read the Space lists sends `nil`, and clients fall back to the ← / → arrows
/// without a visual indicator.
public struct SpaceInfo: Codable, Sendable, Equatable {
    /// One entry per display, main display first. The ordering is load-bearing: every property below
    /// that predates this type described the main display, and reading the first entry keeps them so.
    public let displays: [SpaceDisplay]

    public init(displays: [SpaceDisplay]) {
        self.displays = displays
    }

    public var count: Int { displays.first?.count ?? 0 }
    public var current: Int? { displays.first?.current }
    public var previews: [SpacePreview] { displays.flatMap(\.previews) }
    public var totalCount: Int { displays.reduce(0) { $0 + $1.count } }

    private enum CodingKeys: String, CodingKey {
        case displays
    }

    private enum LegacyCodingKeys: String, CodingKey {
        case count, current, previews
    }

    /// Lenient in both directions: a payload from a host built before this type described more than
    /// one display carries a flat `count`/`current`/`previews` and no `displays` key, and a
    /// synthesised decoder would throw on the missing key, taking the whole catalogue with it.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let displays = try container.decodeIfPresent([SpaceDisplay].self, forKey: .displays) {
            self.displays = displays
            return
        }

        // The old shape carried no display ID, so 0 stands in rather than refusing the catalogue.
        let legacy = try decoder.container(keyedBy: LegacyCodingKeys.self)
        self.displays = [
            SpaceDisplay(
                displayID: 0,
                count: try legacy.decode(Int.self, forKey: .count),
                current: try legacy.decodeIfPresent(Int.self, forKey: .current),
                previews: try legacy.decodeIfPresent([SpacePreview].self, forKey: .previews) ?? []
            )
        ]
    }
}
