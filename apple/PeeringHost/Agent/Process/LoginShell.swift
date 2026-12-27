import Darwin
import Foundation
import PeeringKit

/// The user's login shell, and the one way a command is run in it so their PATH and dotfiles apply.
enum LoginShell {
    private static let timeout: TimeInterval = 6
    /// More than an environment can hold (the kernel caps it near 1 MB), with room for a banner.
    private static let maximumOutputBytes = 4 * 1024 * 1024

    static var path: String {
        let entry = getpwuid(getuid())?.pointee.pw_shell.map { String(cString: $0) }
        return LoginShellCommand.shellPath(passwordEntry: entry, environment: ProcessInfo.processInfo.environment["SHELL"])
    }

    /// What the command printed, or nil when the shell could not be asked: it did not start, ran past the timeout, or printed past the cap.
    /// Started in the home folder, where a login shell starts, so dotfiles that look at the folder see the usual one.
    static func output(of script: String) -> String? {
        guard let result = GroupProcess.run(
            executable: path,
            arguments: LoginShellCommand.arguments(running: script),
            directory: FileManager.default.homeDirectoryForCurrentUser,
            environment: ProcessInfo.processInfo.environment,
            outputLimit: maximumOutputBytes,
            timeout: timeout
        ), !result.timedOut, !result.stopped else { return nil }
        // Decoded leniently: a banner in some other encoding must not cost the answer behind it.
        return LoginShellCommand.answer(in: String(decoding: result.output, as: UTF8.self))
    }
}
