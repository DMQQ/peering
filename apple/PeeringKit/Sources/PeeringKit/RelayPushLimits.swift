import Foundation
import RemoteCore

/// What a `notifyDevice` may carry before the relay answers `error` and takes none of it. All in UTF-8 bytes.
public enum RelayPushLimits {
    // relay/src/signalling/notify.rs, `DeviceNotice::fits`.
    public static let titleBytes = 256
    public static let bodyBytes = 512
    public static let sourceBytes = 128
    public static let categoryBytes = 128
    public static let sessionIDBytes = 128
    public static let approvalIDBytes = 256
    public static let optionBytes = RelayPushQuestion.maxAnswerBytes
    public static let maxOptions = 4
    public static let maxQuestions = 4

    public struct Fitted: Sendable, Equatable {
        public let title: String
        public let body: String
        public let source: String?
        public let action: RelayPushAction?
    }

    /// The one place a notification is made to fit the relay: text is cut on a character boundary and ends in an ellipsis.
    public static func fit(title: String, body: String, source: String?, action: RelayPushAction?) -> Fitted {
        Fitted(
            title: cut(title, toBytes: titleBytes),
            body: cut(body, toBytes: bodyBytes),
            source: source.map { cut($0, toBytes: sourceBytes) },
            action: action.flatMap(fit)
        )
    }

    public static func cut(_ text: String, toBytes limit: Int) -> String {
        guard text.utf8.count > limit else { return text }
        let ellipsis = "\u{2026}"
        var kept = ""
        var used = ellipsis.utf8.count
        for character in text {
            let size = String(character).utf8.count
            guard used + size <= limit else { break }
            kept.append(character)
            used += size
        }
        return kept.trimmingCharacters(in: .whitespacesAndNewlines) + ellipsis
    }

    /// An action whose ids do not fit is dropped, leaving a plain notice. Questions keep the existing rule: all of them, or none.
    private static func fit(_ action: RelayPushAction) -> RelayPushAction? {
        guard action.category.utf8.count <= categoryBytes,
              action.sessionID.utf8.count <= sessionIDBytes,
              action.approvalID.utf8.count <= approvalIDBytes
        else { return nil }
        let answers = action.answers.count <= maxOptions ? action.answers.map { cut($0, toBytes: optionBytes) } : []
        let questions = action.questions.count <= maxQuestions && action.questions.allSatisfy(\.fitsTheRelay) ? action.questions : []
        return RelayPushAction(
            category: action.category, sessionID: action.sessionID, approvalID: action.approvalID,
            answers: answers, questions: questions
        )
    }
}
