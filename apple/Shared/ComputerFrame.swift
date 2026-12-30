import CoreGraphics

/// The computer a paired host is drawn as, in the app and in its widgets. The raw values are stored.
nonisolated enum ComputerFrame: String, Codable, Hashable, Sendable, CaseIterable {
    case macBook
    case olderMacBook
    case iMac
    case macMini
    case windowsPC

    /// - Parameter model: what the host calls itself: a product name (`MacBook Pro (14-inch, 2023)`), or an Intel Mac's identifier (`iMac19,1`), which has none.
    /// A host that named nothing keeps the MacBook every version before this drew.
    init(model: String?, isWindows: Bool) {
        if isWindows { self = .windowsPC; return }
        let name = (model ?? "").lowercased().filter { !$0.isWhitespace }
        if name.hasPrefix("imac") {
            self = .iMac
        } else if name.hasPrefix("macmini") || name.hasPrefix("macstudio") || name.hasPrefix("macpro") {
            self = .macMini
        } else if name.hasPrefix("macbook") {
            self = Self.hasNotch(name) ? .macBook : .olderMacBook
        } else {
            self = .macBook
        }
    }

    /// The 14-inch MacBook Pro always had one, the 16-inch from 2021, the Air from 2022. No year in the name is taken for a new Mac.
    private static func hasNotch(_ name: String) -> Bool {
        // Only an Intel Mac reports an identifier in place of a name, and none of those has a notch.
        guard !name.contains(#/^macbook(pro|air)?\d/#) else { return false }
        let year = name.firstMatch(of: #/20\d\d/#).flatMap { Int($0.output) } ?? .max
        if name.hasPrefix("macbookpro") { return !name.contains("13-inch") && !name.contains("15-inch") && year >= 2021 }
        return name.hasPrefix("macbookair") && year >= 2022
    }
}

nonisolated extension ComputerFrame {
    /// The page every drawing but the MacBook's is laid out on; the MacBook keeps the site's own numbers and fills the same width.
    static let canvas = CGSize(width: 240, height: 157)
    /// The MacBook's screen on that page, which makes a drawing given a MacBook's screen width as wide as the MacBook.
    static let macBookScreenWidth: CGFloat = 218

    /// Where the wallpaper is drawn. A Mac mini has no screen, so its whole box stands in for one.
    var focus: CGRect {
        switch self {
        case .macBook: CGRect(x: 11, y: 6, width: Self.macBookScreenWidth, height: 139)
        case .olderMacBook: CGRect(x: 20, y: 13, width: 200, height: 125)
        case .iMac: CGRect(x: 26, y: 7, width: 188, height: 103)
        case .macMini: CGRect(x: 50, y: 5, width: 140, height: 140)
        case .windowsPC: CGRect(x: 5.2, y: 31.2, width: 145.6, height: 91.4)
        }
    }

    var hasScreen: Bool { self != .macMini }
}
