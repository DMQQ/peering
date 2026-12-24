import AppKit

/// Running apps' icons, kept between catalogue builds: rendering and encoding each one again on every window change was steady work for nothing.
enum RunningIcons {
    nonisolated(unsafe) private static let cache = NSCache<NSString, NSData>()

    nonisolated static func icon(for processID: pid_t) -> Data? {
        // The launch time guards against a reused process ID showing the last app's icon.
        let launched = NSRunningApplication(processIdentifier: processID)?.launchDate?.timeIntervalSince1970 ?? 0
        let key = "\(processID)-\(launched)" as NSString
        if let cached = cache.object(forKey: key) { return cached as Data }
        let data = ScreenCaptureSourceResolver.applicationIcon(for: processID)
        if let data { cache.setObject(data as NSData, forKey: key) }
        return data
    }
}
