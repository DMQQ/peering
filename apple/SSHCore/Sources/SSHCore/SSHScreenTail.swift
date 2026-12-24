import Foundation

/// The few lines a server's card shows of its last shell.
public enum SSHScreenTail {
    public static let count = 4
    public static let width = 60

    public static func lines(from screen: [String]) -> [String] {
        screen
            .filter { !$0.allSatisfy(\.isWhitespace) }
            .suffix(count)
            .map { String($0.prefix(width)) }
    }
}
