import Foundation

/// What the on-device model is asked about a shell, and how its answers are read. The model only ever proposes: a command it returns is put in the field for the user to send.
public enum TerminalAssist {
    public struct FailureExplanation: Equatable, Sendable {
        public let cause: String
        public let fix: String?

        public init(cause: String, fix: String?) {
            self.cause = cause
            self.fix = fix
        }
    }

    /// The model reads only so much: the end of the output is where the error is.
    static let outputLineLimit = 30

    public static let failureInstructions = """
        You help someone using a terminal from their phone. A command just failed. \
        Answer in exactly two lines. \
        First line: CAUSE: the likely reason in one short sentence. \
        Second line: FIX: one shell command that would fix it, or FIX: none. \
        Never add anything else.
        """

    public static func failurePrompt(command: String?, exitStatus: Int32, outputLines: [String], platform: HostPlatform) -> String {
        var lines = ["Shell: \(shellName(platform))"]
        if let command { lines.append("Command: \(command)") }
        lines.append("Exit status: \(exitStatus)")
        lines.append("Last output:")
        lines += outputLines.suffix(outputLineLimit)
        return lines.joined(separator: "\n")
    }

    /// `nil` when the answer has no usable cause, so nothing is shown rather than something garbled.
    public static func explanation(from answer: String) -> FailureExplanation? {
        var cause: String?
        var fix: String?
        for line in answer.split(whereSeparator: \.isNewline).map({ $0.trimmingCharacters(in: .whitespaces) }) {
            if let value = value(of: "CAUSE:", in: line) { cause = value }
            if let value = value(of: "FIX:", in: line) { fix = command(from: value) }
        }
        guard let cause, !cause.isEmpty else { return nil }
        return FailureExplanation(cause: cause, fix: fix)
    }

    public static let wordsInstructions = """
        You turn a request written in plain words into one shell command. \
        Answer with the command only, on one line, with no explanation and no code fences.
        """

    public static func wordsPrompt(request: String, platform: HostPlatform) -> String {
        "Shell: \(shellName(platform))\nRequest: \(request)"
    }

    /// The first line that reads as a command, with code fences, backticks and a leading prompt sign removed. `nil` for "none" or an empty answer.
    public static func command(from answer: String) -> String? {
        let lines = answer
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("```") }
        guard var line = lines.first else { return nil }
        line = line.trimmingCharacters(in: CharacterSet(charactersIn: "`"))
        for prompt in ["$ ", "> ", "PS> "] where line.hasPrefix(prompt) {
            line.removeFirst(prompt.count)
        }
        line = line.trimmingCharacters(in: .whitespaces)
        guard !line.isEmpty, line.lowercased().trimmingCharacters(in: .punctuationCharacters) != "none" else { return nil }
        return line
    }

    private static func value(of label: String, in line: String) -> String? {
        guard line.uppercased().hasPrefix(label) else { return nil }
        return String(line.dropFirst(label.count)).trimmingCharacters(in: .whitespaces)
    }

    private static func shellName(_ platform: HostPlatform) -> String {
        platform == .windows ? "PowerShell on Windows" : "zsh on macOS"
    }
}
