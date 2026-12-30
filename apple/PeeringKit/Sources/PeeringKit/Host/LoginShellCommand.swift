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

    /// Prints each of `commands` the shell can run, a line each. One plain statement per command: fish cannot read a `for … do … done`, and says nothing at all.
    public static func script(naming commands: [String]) -> String {
        commands.map { "command -v \($0) >/dev/null 2>&1 && echo \($0)" }.joined(separator: "; ")
    }

    public static func names(_ commands: [String], in answer: String) -> [String] {
        let lines = Set(answer.split(separator: "\n").map(String.init))
        return commands.filter(lines.contains)
    }
}
