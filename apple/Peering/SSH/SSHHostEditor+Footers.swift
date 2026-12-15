import SSHCore
import SwiftUI

extension SSHHostEditor {
    static func signInFooter(method: Method, isKeyRemoved: Bool) -> String {
        switch method {
        case .password:
            return String(localized: "A remembered password is kept in this iPhone's keychain, readable only after the first unlock and never copied to another device.")
        case .key where isKeyRemoved:
            // The key-taken-away state says what it means for the next connection.
            return String(localized: "The key is forgotten when you save. Nothing on the server changes, and the next connection will ask for a password.")
        case .key:
            return String(localized: "A key replaces the password for this server, it does not sit beside one. The private half is kept in this iPhone's keychain; the public half is the line you put in `~/.ssh/authorized_keys` on the server.")
        }
    }

    static func lockFooter(_ lock: SSHHostLock) -> String {
        switch lock {
        case .off:
            return String(localized: "A tap on this server opens a shell straight away.")
        case .passcode:
            return String(localized: "Six digits, kept in this iPhone's keychain. Setting the lock back to Nothing forgets it.")
        case .biometrics:
            return String(localized: "\(DeviceAuthentication.biometryName) asks for you before the shell opens. The device passcode is accepted as a fallback, so re-enrolling your face cannot shut you out of your own server.")
        }
    }

    static func sentence(for problem: SSHHostDraftProblem) -> String {
        switch problem {
        case .missingHost:
            return String(localized: "Add the server's host name or address to save it.")
        case .missingUser:
            return String(localized: "Add the user to sign in as to save it.")
        case .badPort:
            return String(localized: "The port is a number from 1 to 65535.")
        case .passcodeNotSet:
            return String(localized: "Choose the passcode, or set the lock to Nothing.")
        case .keyNotAdded:
            return String(localized: "Add a key, or sign in with a password instead.")
        }
    }
}
