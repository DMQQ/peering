import Foundation
import RemoteCore

/// Which build of the Mac app is on the other end: only the app's version and build and the OS version, never a machine name or serial.
public struct HostBuild: Equatable, Sendable {
    public var appVersion: String?
    public var appBuild: String?
    public var systemVersion: String?

    public init(appVersion: String?, appBuild: String?, systemVersion: String?) {
        self.appVersion = Self.nonBlank(appVersion)
        self.appBuild = Self.nonBlank(appBuild)
        self.systemVersion = Self.nonBlank(systemVersion)
    }

    /// `nil` for a Mac that said none of it, which is every build from before the hello carried it.
    public init?(hello: ServerHello) {
        self.init(appVersion: hello.hostAppVersion, appBuild: hello.hostAppBuild, systemVersion: hello.hostSystemVersion)
        guard appVersion != nil || appBuild != nil || systemVersion != nil else { return nil }
    }

    /// What the Mac puts in its hello.
    public static func ofThisApp(
        info: [String: Any]? = Bundle.main.infoDictionary,
        system: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion
    ) -> HostBuild {
        HostBuild(
            appVersion: info?["CFBundleShortVersionString"] as? String,
            appBuild: info?["CFBundleVersion"] as? String,
            systemVersion: "\(system.majorVersion).\(system.minorVersion).\(system.patchVersion)"
        )
    }

    /// An event sent with no Mac open carries none, so a stale version never labels a report the Mac had nothing to do with.
    public static func carriedByEvents(ofActiveSession build: HostBuild?, isOpen: Bool) -> HostBuild? {
        isOpen ? build : nil
    }

    public var analyticsProperties: [String: String] {
        var properties: [String: String] = [:]
        if let appVersion { properties["mac_app_version"] = appVersion }
        if let appBuild { properties["mac_app_build"] = appBuild }
        if let systemVersion { properties["mac_os_version"] = systemVersion }
        return properties
    }

    private static func nonBlank(_ text: String?) -> String? {
        guard let text, !text.isEmpty else { return nil }
        return text
    }
}
