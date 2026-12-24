import Foundation

/// What stops a server being saved, named so the form can say it rather than leave its button dead.
public enum SSHHostDraftProblem: Sendable, Equatable {
    case missingHost
    case missingUser
    case badPort
    case passcodeNotSet
    case keyNotAdded
}

/// Where a numbered setup step stands.
public enum SSHSetupStepState: Sendable, Equatable {
    case done, current, pending
}

public enum SSHHostDraft {
    public static func port(_ text: String) -> Int? {
        guard let value = Int(text.trimmingCharacters(in: .whitespaces)), (1...65535).contains(value) else { return nil }
        return value
    }

    /// The first problem in the order the form shows its fields, so the sentence points at the highest one to fix.
    public static func problem(
        hostname: String,
        username: String,
        port: String,
        needsPasscode: Bool,
        needsKey: Bool
    ) -> SSHHostDraftProblem? {
        if hostname.trimmingCharacters(in: .whitespaces).isEmpty { return .missingHost }
        if self.port(port) == nil { return .badPort }
        if username.trimmingCharacters(in: .whitespaces).isEmpty { return .missingUser }
        if needsPasscode { return .passcodeNotSet }
        if needsKey { return .keyNotAdded }
        return nil
    }

    /// Where, who, how to sign in, lock. The first unfinished step is the current one.
    public static func stepStates(
        hostname: String,
        username: String,
        port: String,
        hasSignIn: Bool,
        hasLock: Bool
    ) -> [SSHSetupStepState] {
        let finished = [
            !hostname.trimmingCharacters(in: .whitespaces).isEmpty && self.port(port) != nil,
            !username.trimmingCharacters(in: .whitespaces).isEmpty,
            hasSignIn,
            hasLock,
        ]
        let current = finished.firstIndex(of: false) ?? finished.count
        return finished.indices.map { $0 < current ? .done : $0 == current ? .current : .pending }
    }
}
