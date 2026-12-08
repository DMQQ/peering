import Foundation

/// Finding a window by what it is about rather than its exact title: the model gets a numbered list and answers with numbers, which are checked against the list.
public enum WindowDescriptionSearch {
    public struct Candidate: Sendable, Hashable {
        public let id: String
        public let title: String
        public let application: String

        public init(id: String, title: String, application: String) {
            self.id = id
            self.title = title
            self.application = application
        }
    }

    public static let maximumCandidates = 60
    public static let maximumResults = 5
    /// Shorter queries are still being typed, and a substring match serves them.
    public static let minimumQueryLength = 3

    public static let instructions = """
        You help someone find a window on their Mac from a description. You get a numbered list of windows \
        as application and title. Answer with the numbers of the windows that match the description, \
        best match first, separated by commas, at most five. Answer none if nothing matches. Write nothing else.
        """

    public static func shouldAsk(query: String, substringMatches: Int) -> Bool {
        query.trimmingCharacters(in: .whitespaces).count >= minimumQueryLength && substringMatches == 0
    }

    public static func prompt(query: String, candidates: [Candidate]) -> String {
        let list = candidates.prefix(maximumCandidates).enumerated().map { index, candidate in
            "\(index + 1). \(candidate.application): \(candidate.title)"
        }
        return (["Description: \(query)", "Windows:"] + list).joined(separator: "\n")
    }

    /// The ids of the numbered candidates the answer names, once each, in its order. Numbers outside the list are dropped.
    public static func ids(fromAnswer answer: String, candidates: [Candidate]) -> [String] {
        let offered = Array(candidates.prefix(maximumCandidates))
        var seen = Set<Int>()
        let numbers = answer.split { !$0.isNumber }.compactMap { Int($0) }
        return numbers
            .filter { $0 >= 1 && $0 <= offered.count && seen.insert($0).inserted }
            .prefix(maximumResults)
            .map { offered[$0 - 1].id }
    }
}
