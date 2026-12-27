/// How a command is handed to the user's login shell, so every caller reads the same dotfiles and skips the same banner.
public enum LoginShellCommand {
    static let marker = "<PEERING>"
    static let fallbackShell = "/bin/zsh"

    /// The password database first: it is what Terminal starts, while `SHELL` is whatever launched the host and may be missing or another shell.
    public static func shellPath(passwordEntry: String?, environment: String?) -> String {
        [passwordEntry, environment].compactMap { $0 }.first { !$0.isEmpty } ?? fallbackShell
    }

    /// Login and interactive, so the profile and the rc file are both read: a PATH set in `.zshrc` counts.
    /// The script is one argument, so nothing quotes or reads it before the login shell does.
    public static func arguments(running script: String) -> [String] {
        ["-l", "-i", "-c", "printf '\(marker)\\n'; \(script)"]
    }

    /// Startup files may print before the command, so only what follows the marker counts. Nil when nothing was printed at all.
    public static func answer(in output: String) -> String? {
        guard let found = output.range(of: marker + "\n") else { return output.isEmpty ? nil : output }
        return String(output[found.upperBound...])
    }
}
