import Foundation

/// The folders chats were last started in, per agent, newest first.
public enum AgentFolderHistory {
    public static let key = "Peering.agentFolders"
    public static let limit = 25

    public struct Entry: Codable, Equatable, Sendable {
        public let agentID: String
        public let path: String
        public let macName: String
        public let date: Date

        public init(agentID: String, path: String, macName: String, date: Date) {
            self.agentID = agentID
            self.path = path
            self.macName = macName
            self.date = date
        }
    }

    public static func load(from defaults: UserDefaults = .standard) -> [Entry] {
        guard let data = defaults.data(forKey: key),
              let entries = try? JSONDecoder().decode([Entry].self, from: data)
        else { return [] }
        return entries.sorted { $0.date > $1.date }
    }

    /// The folders new terminals were started in, which the terminals tab lists as its history.
    public static let terminalAgentID = "terminal"

    public static func clear(agentID: String, in defaults: UserDefaults = .standard) {
        let kept = load(from: defaults).filter { $0.agentID != agentID }
        if let data = try? JSONEncoder().encode(kept) {
            defaults.set(data, forKey: key)
        }
    }

    /// The home folder is what starting with nothing means, so recording no choice as a recent would add a row that says nothing.
    public static func record(
        directory: String?,
        agentID: String,
        macName: String?,
        at date: Date = .now,
        in defaults: UserDefaults = .standard
    ) {
        guard let directory else { return }
        var entries = load(from: defaults).filter { !($0.agentID == agentID && $0.path == directory) }
        entries.insert(Entry(agentID: agentID, path: directory, macName: macName ?? "", date: date), at: 0)
        if let data = try? JSONEncoder().encode(Array(entries.prefix(limit))) {
            defaults.set(data, forKey: key)
        }
    }
}

public enum AgentFolderPath {
    /// The `/Users/<name>` folder a path lies in, or nil for a path outside any user's folder. Browsers stop climbing there: nobody picks a working folder in `/` or `/Users`.
    public static func userHome(containing path: String?) -> String? {
        guard let path else { return nil }
        let parts = path.split(separator: "/", omittingEmptySubsequences: true)
        guard parts.count >= 2, parts[0] == "Users" else { return nil }
        return "/Users/" + parts[1]
    }

    /// Whether a listing of `listed` answers a page that asked for `requested` (nil asks for home). Replies carry no
    /// request id and a slow folder (Desktop waits on a privacy check) can answer after the next page has asked.
    public static func listing(_ listed: String?, answers requested: String?, home: String?) -> Bool {
        guard let listed else { return false }
        if let requested { return sameFolder(listed, requested) }
        if let home { return sameFolder(listed, home) }
        return listed == userHome(containing: listed)
    }

    /// The Mac answers with the path it standardised: no trailing slash, no `/private` in front of `/tmp`, `/var` or `/etc`, and names in its own Unicode form. Comparing the raw strings left a page waiting forever for a reply it had already received.
    static func sameFolder(_ listed: String, _ requested: String) -> Bool {
        canonical(listed) == canonical(requested)
    }

    private static func canonical(_ path: String) -> String {
        var result = path.precomposedStringWithCanonicalMapping
        while result.count > 1, result.hasSuffix("/") { result.removeLast() }
        for prefix in ["/private/tmp", "/private/var", "/private/etc"] where result == prefix || result.hasPrefix(prefix + "/") {
            result.removeFirst("/private".count)
        }
        return result
    }

    public static func parent(of path: String?) -> String? {
        guard let path, path.count > 1 else { return nil }
        let parent = (path as NSString).deletingLastPathComponent
        return parent.isEmpty ? "/" : parent
    }

    public static func name(of path: String) -> String {
        path == "/" ? "/" : (path as NSString).lastPathComponent
    }

    /// The path as a person reads it: the Mac's home folder written as `~`, so a deep folder does not open with the user's account name.
    public static func display(_ path: String, home: String?) -> String {
        guard let home, !home.isEmpty, home != "/" else { return path }
        if path == home { return "~" }
        if path.hasPrefix(home + "/") { return "~" + path.dropFirst(home.count) }
        return path
    }
}
