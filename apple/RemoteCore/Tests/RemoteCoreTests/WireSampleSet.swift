import Foundation
import RemoteCore

/// One of every case of an enum that crosses the wire, with the bytes each has always encoded to.
protocol WireSampleSet {
    associatedtype Value: Codable & Equatable & Sendable
    associatedtype Name: CaseIterable & Hashable & Sendable
    static var all: [Value] { get }
    static func name(of value: Value) -> Name
    /// Each case's JSON with its keys sorted, so the comparison does not hang on the order an encoder writes them in.
    static var golden: [Name: String] { get }
}

extension WireSampleSet {
    /// Everything wrong with the set, a line each: a case with no sample, a sample with no golden bytes (the line carries the bytes to paste), bytes that changed, or bytes this build no longer reads back.
    static func problems() -> [String] {
        let sampled = Set(all.map(name(of:)))
        var found = Name.allCases.filter { !sampled.contains($0) }.map { "\(Self.self) has no sample for .\($0)" }
        for value in all {
            let name = name(of: value)
            guard let expected = golden[name] else {
                found.append("\(Self.self) has no golden bytes for .\(name), which encodes as \(WireSampleValues.sortedJSON(value) ?? "nothing")")
                continue
            }
            found += WireSampleValues.problems(with: value, golden: expected).map { "\(Self.self) .\(name) \($0)" }
        }
        return found
    }
}

enum WireSampleValues {
    static let id = UUID(uuid: (0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15))
    static let date = Date(timeIntervalSinceReferenceDate: 700_000_000)
    static let terminal = TerminalSessionInfo(id: id, name: "zsh", isRunning: true, columns: 80, rows: 24, createdAt: date)
    static let entry = RemoteDirectoryEntry(
        name: "a.txt", isDirectory: false, isSymlink: false, size: 2, permissions: "-rw-r--r--", modified: date
    )
    static let toolCall = AgentToolCall(
        id: "c1", name: "Write", title: "Write a.txt", detail: "2 lines", filePath: "/tmp/a.txt", diff: "+a",
        questions: [AgentQuestion(header: "Pick", question: "Which?", options: [AgentToolOption(label: "Yes", detail: "do it")])],
        plan: [AgentPlanStep(text: "Edit", status: .inProgress)]
    )
    static let streamEvent = AgentStreamEvent(index: 7, payload: .toolStarted(call: toolCall))
    static let agentSession = AgentSessionInfo(
        id: id, agentID: "claude", title: "Site", directory: "/tmp/site", state: .working, lastIndex: 7, model: "large",
        permissionMode: .acceptEdits, permissionModes: [.manual, .acceptEdits], modelChoices: ["large", "small"],
        usage: AgentUsage(inputTokens: 10), createdAt: date
    )
    static let routine = AgentRoutine(
        id: id, name: "Nightly", agentID: "claude", directory: "/tmp/site", prompt: "test",
        schedule: .daily(hour: 9, minute: 15, weekdays: [2]), permissionMode: .auto, isEnabled: true, stopAfterMinutes: 20,
        notifiesWhenDone: true, lastRun: AgentRoutineRun(startedAt: date, outcome: .succeeded, detail: "ok", sessionID: id),
        nextRunAt: date
    )

    static func sortedJSON<Value: Encodable>(_ value: Value) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(value)).map { String(decoding: $0, as: UTF8.self) }
    }

    /// What is wrong between `value` and the bytes it has always encoded to, as the ends of sentences about it.
    static func problems<Value: Codable & Equatable>(with value: Value, golden: String) -> [String] {
        var found: [String] = []
        let now = sortedJSON(value)
        if now != golden { found.append("now encodes as \(now ?? "nothing"), was \(golden)") }
        if (try? MessageCodec.decode(Value.self, from: Data(golden.utf8))) != value { found.append("is no longer read back from its bytes") }
        // What is really sent has its keys in the encoder's own order, so it is compared as JSON and not as bytes.
        let sent = (try? MessageCodec.encode(value)).flatMap(json)
        if sent == nil || sent != json(Data(golden.utf8)) { found.append("is sent as something other than its golden bytes") }
        return found
    }

    private static func json(_ data: Data) -> NSObject? {
        try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) as? NSObject
    }
}
