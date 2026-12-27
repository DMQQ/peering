import CoreGraphics
import Foundation

/// The full set of capture sources the host offers, pushed atomically so a client never sees entries it cannot select.
public struct CaptureCatalog: Codable, Sendable, Equatable {
    /// Bounded because every entry carries an icon of up to ``maximumIconByteCount``; applied with `prefix`, so an overflow drops by alphabet.
    public static let maximumInstalledApplicationCount = 250
    public let displays: [CaptureSourceDescriptor]
    public let applications: [CaptureSourceDescriptor]
    public let windows: [CaptureSourceDescriptor]
    public let installedApplications: [InstalledApplicationDescriptor]
    public let spaceInfo: SpaceInfo?
    /// The bundle identifiers the Mac's Dock has pinned, in its order. Optional and additive: `nil` is a host from before this field, and an older client ignores the key.
    public let dockBundleIdentifiers: [String]?
    /// Every regular app the Mac is running, window or not: `applications` lists only those with something on screen. Optional and additive, like the Dock.
    public let runningBundleIdentifiers: [String]?

    public init(
        displays: [CaptureSourceDescriptor] = [],
        applications: [CaptureSourceDescriptor] = [],
        windows: [CaptureSourceDescriptor] = [],
        installedApplications: [InstalledApplicationDescriptor] = [],
        spaceInfo: SpaceInfo? = nil,
        dockBundleIdentifiers: [String]? = nil,
        runningBundleIdentifiers: [String]? = nil
    ) {
        self.displays = displays
        self.applications = applications
        self.windows = windows
        self.installedApplications = Array(installedApplications.prefix(Self.maximumInstalledApplicationCount))
        self.spaceInfo = spaceInfo
        self.dockBundleIdentifiers = dockBundleIdentifiers
        self.runningBundleIdentifiers = runningBundleIdentifiers
    }

    public var all: [CaptureSourceDescriptor] { displays + applications + windows }

    public func descriptor(for source: CaptureSource) -> CaptureSourceDescriptor? {
        all.first { $0.source == source }
    }

    public func windows(ofApplication bundleIdentifier: String) -> [CaptureSourceDescriptor] {
        windows.filter { $0.bundleIdentifier == bundleIdentifier }
    }

    /// Raising such an app leaves it to the Mac which window the picture lands on, so the person is asked.
    public func offersWindowChoice(application bundleIdentifier: String) -> Bool {
        windows(ofApplication: bundleIdentifier).count > 1
    }

    /// A defensive view for clients receiving a catalogue from an older or custom host which may put
    /// a running bundle in both sections.
    public var installedApplicationsNotRunning: [InstalledApplicationDescriptor] {
        let runningBundleIDs = Set(applications.compactMap(\.bundleIdentifier))
        return installedApplications.filter { !runningBundleIDs.contains($0.bundleIdentifier) }
    }

    /// Sent ahead of the whole on a new connection: the installed apps' icons are megabytes, and everything else waited behind them.
    public var withoutInstalledApplications: CaptureCatalog {
        CaptureCatalog(
            displays: displays, applications: applications, windows: windows, spaceInfo: spaceInfo,
            dockBundleIdentifiers: dockBundleIdentifiers, runningBundleIdentifiers: runningBundleIdentifiers
        )
    }

    private enum CodingKeys: String, CodingKey {
        case displays, applications, windows, installedApplications, spaceInfo, dockBundleIdentifiers, runningBundleIdentifiers
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        displays = try values.decodeIfPresent([CaptureSourceDescriptor].self, forKey: .displays) ?? []
        applications = try values.decodeIfPresent([CaptureSourceDescriptor].self, forKey: .applications) ?? []
        windows = try values.decodeIfPresent([CaptureSourceDescriptor].self, forKey: .windows) ?? []
        installedApplications = Array((try values.decodeIfPresent(
            [InstalledApplicationDescriptor].self,
            forKey: .installedApplications
        ) ?? []).prefix(Self.maximumInstalledApplicationCount))
        spaceInfo = try values.decodeIfPresent(SpaceInfo.self, forKey: .spaceInfo)
        dockBundleIdentifiers = try values.decodeIfPresent([String].self, forKey: .dockBundleIdentifiers)
        runningBundleIdentifiers = try values.decodeIfPresent([String].self, forKey: .runningBundleIdentifiers)
    }
}
