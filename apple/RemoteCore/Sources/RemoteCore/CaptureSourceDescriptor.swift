import CoreGraphics
import Foundation

/// One entry in the list of things the host can capture, as pushed to the client.
public struct CaptureSourceDescriptor: Codable, Sendable, Identifiable, Hashable {
    /// Icons are host-rendered PNGs, a hard ceiling since the whole catalogue is one control message.
    public static let maximumIconByteCount = 48 * 1_024

    public enum Kind: String, Codable, Sendable, WireEnum {
        case display, application, window
    }

    public let id: String
    public let kind: Kind
    public let title: String
    public let subtitle: String?
    public let bundleIdentifier: String?
    public let iconPNGData: Data?
    /// A photograph of this source's content, set only for applications and only when the host was asked, so absent is the ordinary state.
    public let thumbnail: SourceThumbnail?
    public let source: CaptureSource
    /// Real pixel dimensions of the captured content, not points: `SCDisplay.width`/`height` report
    /// points, so a 5K panel reports half its actual width. This feeds the normalized→pixel mapping,
    /// and getting it wrong drifts the remote cursor on Retina displays.
    public let pixelSize: CGSize
    /// Whether this display was made by the host process, and so removable by a client via ``RemoteCommand/removeVirtualDisplay(displayID:)``. Defaults `false`, including on decode, so an older host's rows offer no remove control.
    public let isManagedVirtualDisplay: Bool
    /// Whether this display exists only in software, including the host's own switch-made one. Unlike ``isManagedVirtualDisplay``, which is true only for displays this phone may remove.
    public let isVirtualDisplay: Bool

    public init(
        kind: Kind,
        title: String,
        subtitle: String? = nil,
        bundleIdentifier: String? = nil,
        iconPNGData: Data? = nil,
        thumbnail: SourceThumbnail? = nil,
        source: CaptureSource,
        pixelSize: CGSize,
        isManagedVirtualDisplay: Bool = false,
        isVirtualDisplay: Bool = false
    ) {
        self.id = source.stableID
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
        self.bundleIdentifier = bundleIdentifier
        self.iconPNGData = Self.boundedIcon(iconPNGData)
        self.thumbnail = thumbnail
        self.source = source
        self.pixelSize = pixelSize
        self.isManagedVirtualDisplay = isManagedVirtualDisplay
        self.isVirtualDisplay = isVirtualDisplay || isManagedVirtualDisplay
    }

    /// This descriptor with a thumbnail attached, or itself when none. A modifier because pictures are taken later, off the capture path.
    public func withThumbnail(_ thumbnail: SourceThumbnail?) -> CaptureSourceDescriptor {
        guard let thumbnail else { return self }
        return CaptureSourceDescriptor(
            kind: kind,
            title: title,
            subtitle: subtitle,
            bundleIdentifier: bundleIdentifier,
            iconPNGData: iconPNGData,
            thumbnail: thumbnail,
            source: source,
            pixelSize: pixelSize,
            isManagedVirtualDisplay: isManagedVirtualDisplay,
            isVirtualDisplay: isVirtualDisplay
        )
    }

    private static func boundedIcon(_ data: Data?) -> Data? {
        guard let data, data.count <= maximumIconByteCount else { return nil }
        return data
    }

    private enum CodingKeys: String, CodingKey {
        case id, kind, title, subtitle, bundleIdentifier, iconPNGData, thumbnail, source, pixelSize,
             isManagedVirtualDisplay, isVirtualDisplay
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        source = try values.decode(CaptureSource.self, forKey: .source)
        id = source.stableID
        kind = try values.decode(Kind.self, forKey: .kind)
        title = try values.decode(String.self, forKey: .title)
        subtitle = try values.decodeIfPresent(String.self, forKey: .subtitle)
        bundleIdentifier = try values.decodeIfPresent(String.self, forKey: .bundleIdentifier)
        pixelSize = try values.decode(CGSize.self, forKey: .pixelSize)
        isManagedVirtualDisplay = try values.decodeIfPresent(Bool.self, forKey: .isManagedVirtualDisplay) ?? false
        isVirtualDisplay = (try values.decodeIfPresent(Bool.self, forKey: .isVirtualDisplay) ?? false)
            || isManagedVirtualDisplay

        // Lenient, unlike the icon below: one oversize picture drops one tile, where a throw would
        // cost the client its whole source list. See ``SourceThumbnail/init(from:)``.
        thumbnail = (try? values.decodeIfPresent(SourceThumbnail.self, forKey: .thumbnail)) ?? nil

        let icon = try values.decodeIfPresent(Data.self, forKey: .iconPNGData)
        guard icon == nil || icon!.count <= Self.maximumIconByteCount else {
            throw DecodingError.dataCorruptedError(
                forKey: .iconPNGData,
                in: values,
                debugDescription: "Application icon exceeds the protocol limit."
            )
        }
        iconPNGData = icon
    }
}

extension CaptureSourceDescriptor: WireListElement {}
