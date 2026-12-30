import Foundation
import RemoteCore

/// What the person put in the dock, in what order. Buttons are named by id; anything this layout has never heard of keeps its default place at the end.
public struct DockLayout: Codable, Equatable, Sendable {
    public struct Shortcut: Codable, Equatable, Sendable, Identifiable {
        public let id: String
        public let label: String
        public let keyCode: UInt16
        public let modifiers: Modifiers
    }

    public struct PinnedApp: Codable, Equatable, Sendable, Identifiable {
        public let bundleIdentifier: String
        public let title: String
        public var id: String { bundleIdentifier }

        public init(bundleIdentifier: String, title: String) {
            self.bundleIdentifier = bundleIdentifier
            self.title = title
        }
    }

    public static let storageKey = "dockLayout"

    public private(set) var order: [String] = []
    public private(set) var hidden: Set<String> = []
    public private(set) var shortcuts: [Shortcut] = []
    public private(set) var pinned: [String: [PinnedApp]] = [:]
    public var showsAppActions = true

    public init() {}

    public init(stored: String) {
        self = (try? JSONDecoder().decode(DockLayout.self, from: Data(stored.utf8))) ?? DockLayout()
        joinArrows()
    }

    /// The four arrows of a dock arranged before they became one button: it stands where the first of them did, and is left out only if all four were.
    private mutating func joinArrows() {
        let four: Set = ["left", "up", "down", "right"]
        if let first = order.firstIndex(where: four.contains), !order.contains("arrows") { order[first] = "arrows" }
        order.removeAll(where: four.contains)
        if hidden.isSuperset(of: four) { hidden.insert("arrows") }
        hidden.subtract(four)
    }

    public var stored: String {
        guard let data = try? JSONEncoder().encode(self) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    private static func slot(in defaults: UserDefaults) -> DefaultsSlot<DockLayout> {
        DefaultsSlot(key: storageKey, defaults: defaults, storedAs: .jsonText)
    }

    /// Every write goes through here or ``reset(in:)``. Views read the key through `@AppStorage`, which redraws them when it changes.
    public func save(to defaults: UserDefaults = .standard) {
        Self.slot(in: defaults).saveOrLog(self)
    }

    public static func reset(in defaults: UserDefaults = .standard) {
        slot(in: defaults).remove()
    }

    static func forgetPins(host: String, in defaults: UserDefaults) {
        guard case .value(var layout) = slot(in: defaults).load(), !layout.pins(host: host).isEmpty else { return }
        layout.setPins([], host: host)
        layout.save(to: defaults)
    }

    /// Every button that can be placed, in the person's order.
    public func ordered(_ builtIn: [String]) -> [String] {
        let all = builtIn + shortcuts.map(\.id)
        let known = order.filter(all.contains)
        return known + all.filter { !known.contains($0) }
    }

    /// The buttons the dock draws.
    public func arranged(_ builtIn: [String]) -> [String] {
        ordered(builtIn).filter { !hidden.contains($0) }
    }

    public mutating func reorder(_ ids: [String]) {
        order = ids
    }

    public mutating func setShown(_ isShown: Bool, _ id: String) {
        if isShown { hidden.remove(id) } else { hidden.insert(id) }
    }

    @discardableResult
    public mutating func add(label: String, keyCode: UInt16, modifiers: Modifiers) -> String {
        let id = "custom:\(UUID().uuidString)"
        shortcuts.append(Shortcut(id: id, label: label, keyCode: keyCode, modifiers: modifiers))
        return id
    }

    public func shortcut(_ id: String) -> Shortcut? {
        shortcuts.first { $0.id == id }
    }

    public mutating func removeShortcut(_ id: String) {
        shortcuts.removeAll { $0.id == id }
        order.removeAll { $0 == id }
        hidden.remove(id)
    }

    public func pins(host: String) -> [PinnedApp] {
        pinned[host] ?? []
    }

    public mutating func setPins(_ apps: [PinnedApp], host: String) {
        pinned[host] = apps.isEmpty ? nil : apps
    }

    public mutating func togglePin(_ app: PinnedApp, host: String) {
        var apps = pins(host: host)
        if let index = apps.firstIndex(where: { $0.bundleIdentifier == app.bundleIdentifier }) {
            apps.remove(at: index)
        } else {
            apps.append(app)
        }
        pinned[host] = apps.isEmpty ? nil : apps
    }
}
