import Foundation
import SSHCore

extension SSHModel {
    /// The server as saved now, not as the shell was opened: an edit made after a failure is what the next attempt should use.
    func savedHost(for terminal: SSHTerminal) -> SSHHost? {
        hosts.first { $0.id == terminal.host.id }
    }

    func signsInWithKey(_ terminal: SSHTerminal) -> Bool {
        let host = savedHost(for: terminal) ?? terminal.host
        if case .key = storedCredential(for: host) { return true }
        return false
    }

    /// Past the lock, like a second shell: this shell already answered it. The stored credential wins over the one typed, since an edit may have replaced it.
    func recover(_ terminal: SSHTerminal, with recovery: SSHRecovery) {
        let host = savedHost(for: terminal) ?? terminal.host
        switch recovery {
        case .retry:
            close(terminal)
            open(host, credential: storedCredential(for: host) ?? terminal.credential, remember: false)
        case .askPassword:
            close(terminal)
            pendingPasswordHost = host
        case .forgetKey:
            forgetKey(for: host)
            recover(terminal, with: .retry)
        case .edit:
            // The editor is the Servers screen's sheet, so the screen answers this one itself.
            break
        }
    }
}
