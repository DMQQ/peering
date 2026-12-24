import Foundation

/// Which of the paths the Mac's index returns are worth showing on a phone.
public enum FileSearchFilter {
    private static let noise: Set<String> = ["node_modules", "DerivedData", "target", "build"]

    public static func best(_ paths: [String], home: String, query: String, limit: Int) -> [String] {
        let needle = query.lowercased()
        let kept = paths.filter { path in
            guard path.hasPrefix(home + "/") else { return false }
            let parts = path.dropFirst(home.count + 1).split(separator: "/")
            guard parts.first != "Library" else { return false }
            return !parts.contains { $0.hasPrefix(".") } && !parts.dropLast().contains { noise.contains(String($0)) }
        }
        func rank(_ path: String) -> (Int, Int, String) {
            let name = (path as NSString).lastPathComponent.lowercased()
            return (name.hasPrefix(needle) ? 0 : 1, path.split(separator: "/").count, path)
        }
        return Array(kept.sorted { rank($0) < rank($1) }.prefix(limit))
    }
}
