import Foundation

final class AgentEnvironment: @unchecked Sendable {
    static let shared = AgentEnvironment()

    private let lock = NSLock()
    private var cachedVariables: [String: String]?
    private var cachedBinaries: [String: String] = [:]

    func variables() -> [String: String] {
        lock.lock()
        if let cached = cachedVariables {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let probed = Self.parseEnvironment(LoginShell.output(of: "/usr/bin/env -0"))
        var environment = probed ?? [:]
        environment["HOME"] = environment["HOME"] ?? NSHomeDirectory()
        environment["USER"] = environment["USER"] ?? NSUserName()
        environment["LOGNAME"] = environment["LOGNAME"] ?? NSUserName()
        environment["SHELL"] = environment["SHELL"] ?? LoginShell.path
        if environment["PATH"]?.isEmpty != false {
            environment["PATH"] = ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
        }
        // Output is parsed, never shown, so the CLI must not draw a spinner.
        environment["NO_COLOR"] = "1"

        // A probe that timed out is retried by the next launch; caching its fallback would strip the user's PATH and keys until the host restarts.
        if probed != nil {
            lock.lock()
            cachedVariables = environment
            lock.unlock()
        }
        return environment
    }

    /// Spawned by absolute path, never via the shell: a dotfile banner would land in the JSONL stdout.
    func binary(named name: String) -> String? {
        guard !name.isEmpty, name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }) else {
            return nil
        }
        lock.lock()
        if let cached = cachedBinaries[name] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        // A banner before the answer is the normal case, so the answer is the last line that is a
        // path, not the first line.
        let output = LoginShell.output(of: "command -v \(name)")
        let path = output?
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .last { $0.hasPrefix("/") }
            ?? Self.commonInstall(of: name)

        // A miss is not cached: a slow dotfile can time the probe out once, and a remembered
        // failure would keep reporting "not installed" until the host restarts.
        if let path {
            lock.lock()
            cachedBinaries[name] = path
            lock.unlock()
        }
        return path
    }

    static func commonInstall(of name: String) -> String? {
        commonInstallDirectories.map { "\($0)/\(name)" }.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    private static let commonInstallDirectories = [
        NSHomeDirectory() + "/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", NSHomeDirectory() + "/.claude/local",
    ]

    /// NUL separated because values may contain newlines; only `KEY=value` chunks count.
    private static func parseEnvironment(_ text: String?) -> [String: String]? {
        guard let text else { return nil }
        var variables: [String: String] = [:]
        for chunk in text.split(separator: "\u{0}", omittingEmptySubsequences: true) {
            guard let equals = chunk.firstIndex(of: "=") else { continue }
            let key = String(chunk[chunk.startIndex..<equals])
            guard !key.isEmpty,
                  key.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }),
                  key.first?.isNumber != true
            else { continue }
            variables[key] = String(chunk[chunk.index(after: equals)...])
        }
        return variables.isEmpty ? nil : variables
    }
}
