import Foundation

/// Adds and removes Peering's hooks in the text of Claude Code's `settings.json`, so every byte that is not one of them stays as the person wrote it.
/// ``ClaudeHookSettings`` says what the file must mean afterwards. This makes it so in place, and refuses when the result does not mean that.
public enum ClaudeHookSettingsEdit {
    public enum Failure: Error, Equatable {
        /// Comments, a trailing comma, another encoding: a strict parser does not read it, and it is not edited blind.
        case notJSON
        case notAnObject
        /// A shape this does not know is refused, never replaced: the file is the user's.
        case unexpectedShape(String)
    }

    private static let hooksKey = "hooks"

    /// An older entry of ours is taken out first, so installing again updates it and never doubles it.
    public static func installing(command: String, into file: Data) throws -> Data {
        let original = try Document(isBlank(file) ? Data("{}\n".utf8) : file)
        let cleared = try original.applying(try removals(in: original))
        let style = JSONTextStyle.of(original.root, in: original.bytes)
        let edited = try cleared.applying(try insertions(of: command, in: cleared, style: style))
        try verify(edited, against: original, installed: command)
        return Data(edited.bytes)
    }

    public static func removing(from file: Data) throws -> Data {
        guard !isBlank(file) else { return file }
        let original = try Document(file)
        let edits = try removals(in: original)
        guard !edits.isEmpty else { return file }
        let edited = try original.applying(edits)
        try verify(edited, against: original, installed: nil)
        return Data(edited.bytes)
    }

    private static func isBlank(_ file: Data) -> Bool {
        file.allSatisfy { $0 == 0x20 || $0 == 0x09 || $0 == 0x0A || $0 == 0x0D }
    }

    // MARK: - The document

    private struct Document {
        let bytes: [UInt8]
        let root: JSONTextNode
        let members: [JSONTextNode.Member]
        let meaning: [String: Any]

        init(_ file: Data) throws {
            let bytes = Array(file)
            // The parser goes first: the scanner only finds positions, and relies on the text being sound.
            guard String(data: file, encoding: .utf8) != nil,
                  let parsed = try? JSONSerialization.jsonObject(with: file, options: .fragmentsAllowed),
                  let root = JSONTextScanner.document(bytes)
            else { throw Failure.notJSON }
            guard let meaning = parsed as? [String: Any], let members = root.members else { throw Failure.notAnObject }
            self.bytes = bytes
            self.root = root
            self.members = members
            self.meaning = meaning
        }

        func applying(_ edits: [JSONTextEdit]) throws -> Document {
            guard let edited = JSONTextEdit.apply(edits, to: bytes), let document = try? Document(Data(edited)) else {
                throw Failure.unexpectedShape(hooksKey)
            }
            return document
        }

        /// Where the member with this name is. A name written twice is refused, because readers disagree on which one counts.
        func index(of name: String, in members: [JSONTextNode.Member], shape: String) throws -> Int? {
            let found = members.indices.filter { JSONTextScanner.text(of: members[$0].key, in: bytes) == name }
            guard found.count <= 1 else { throw Failure.unexpectedShape(shape) }
            return found.first
        }
    }

    // MARK: - Taking ours out

    private enum Pruned {
        /// Every child was ours, so the parent takes the whole thing out and leaves no empty shell behind.
        case whole
        case partly([JSONTextEdit])
    }

    private static func prune(_ container: JSONTextNode, child: (Int) throws -> Pruned) rethrows -> Pruned {
        var edits: [JSONTextEdit] = []
        var gone: Set<Int> = []
        let count = container.children.count
        for index in 0..<count {
            switch try child(index) {
            case .whole: gone.insert(index)
            case .partly(let inner): edits += inner
            }
        }
        if count > 0, gone.count == count { return .whole }
        return .partly(edits + JSONTextEdit.removing(gone, from: container))
    }

    private static func removals(in document: Document) throws -> [JSONTextEdit] {
        guard let index = try document.index(of: hooksKey, in: document.members, shape: hooksKey) else { return [] }
        let hooks = document.members[index].value
        guard let events = hooks.members else { throw Failure.unexpectedShape(hooksKey) }
        let pruned = try prune(hooks) { eventIndex in
            let event = events[eventIndex]
            let shape = hooksKey + "." + (JSONTextScanner.text(of: event.key, in: document.bytes) ?? "")
            guard let groups = event.value.elements, groups.allSatisfy({ $0.members != nil }) else {
                throw Failure.unexpectedShape(shape)
            }
            return try prune(event.value) { try prunedGroup(groups[$0], shape: shape, in: document) }
        }
        switch pruned {
        case .whole: return JSONTextEdit.removing([index], from: document.root)
        case .partly(let edits): return edits
        }
    }

    /// A group whose `hooks` is not a list of objects is left as it is.
    private static func prunedGroup(_ group: JSONTextNode, shape: String, in document: Document) throws -> Pruned {
        guard let members = group.members,
              let index = try document.index(of: hooksKey, in: members, shape: shape),
              let entries = members[index].value.elements, entries.allSatisfy({ $0.members != nil })
        else { return .partly([]) }
        return try prune(members[index].value) { try isOurs(entries[$0], shape: shape, in: document) ? .whole : .partly([]) }
    }

    private static func isOurs(_ entry: JSONTextNode, shape: String, in document: Document) throws -> Bool {
        guard let members = entry.members,
              let index = try document.index(of: "command", in: members, shape: shape),
              case .string = members[index].value.content,
              let command = JSONTextScanner.text(of: members[index].value.range, in: document.bytes)
        else { return false }
        return command.contains("/" + ClaudeHookSettings.commandName)
    }

    // MARK: - Putting ours in

    private static func additions(command: String) -> [(event: String, group: JSONTextValue)] {
        func group(matcher: String?, timeout: Int) -> JSONTextValue {
            let entry = JSONTextValue.object([("type", .string("command")), ("command", .string(command)), ("timeout", .number(timeout))])
            return .object((matcher.map { [("matcher", JSONTextValue.string($0))] } ?? []) + [(hooksKey, .array([entry]))])
        }
        return [
            ("PermissionRequest", group(matcher: nil, timeout: ClaudeHookSettings.permissionTimeoutSeconds)),
            ("Notification", group(matcher: ClaudeHookSettings.notificationMatcher, timeout: ClaudeHookSettings.notificationTimeoutSeconds)),
            ("Stop", group(matcher: nil, timeout: ClaudeHookSettings.notificationTimeoutSeconds)),
        ]
    }

    private static func insertions(of command: String, in document: Document, style: JSONTextStyle) throws -> [JSONTextEdit] {
        let additions = additions(command: command)
        guard let index = try document.index(of: hooksKey, in: document.members, shape: hooksKey) else {
            let hooks = JSONTextValue.object(additions.map { ($0.event, .array([$0.group])) })
            return [style.appending([.member(hooksKey, hooks)], to: document.root, in: document.bytes)]
        }
        let hooks = document.members[index].value
        guard let events = hooks.members else { throw Failure.unexpectedShape(hooksKey) }
        var edits: [JSONTextEdit] = []
        var missing: [JSONTextItem] = []
        for addition in additions {
            let shape = hooksKey + "." + addition.event
            guard let eventIndex = try document.index(of: addition.event, in: events, shape: shape) else {
                missing.append(.member(addition.event, .array([addition.group])))
                continue
            }
            guard events[eventIndex].value.elements != nil else { throw Failure.unexpectedShape(shape) }
            edits.append(style.appending([.element(addition.group)], to: events[eventIndex].value, in: document.bytes))
        }
        if !missing.isEmpty { edits.append(style.appending(missing, to: hooks, in: document.bytes)) }
        return edits
    }

    // MARK: - Checking the result

    /// Before anyone writes the edit: what is not ours must mean what it meant, and ours must be all there or all gone.
    private static func verify(_ edited: Document, against original: Document, installed command: String?) throws {
        let oursAreRight = if let command { endsWithOurs(edited.meaning, command: command) } else { try removals(in: edited).isEmpty }
        guard oursAreRight,
              let before = try? ClaudeHookSettings.removing(from: original.meaning),
              let after = try? ClaudeHookSettings.removing(from: edited.meaning),
              NSDictionary(dictionary: before).isEqual(to: after)
        else { throw Failure.unexpectedShape(hooksKey) }
    }

    private static func endsWithOurs(_ settings: [String: Any], command: String) -> Bool {
        guard let expected = (try? ClaudeHookSettings.installing(command: command, into: [:]))?[hooksKey] as? [String: [[String: Any]]],
              let hooks = settings[hooksKey] as? [String: Any]
        else { return false }
        return expected.allSatisfy { event, groups in
            guard let last = (hooks[event] as? [[String: Any]])?.last, let ours = groups.first else { return false }
            return NSDictionary(dictionary: last).isEqual(to: ours)
        }
    }
}
