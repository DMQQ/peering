import Foundation
import Testing
@testable import PeeringKit

/// Files the edit meets in the wild: odd spacing, nothing in them, and ones it must refuse.
struct ClaudeHookSettingsEditEdgeTests {
    private typealias Base = ClaudeHookSettingsEditTests

    static let unusual: [String] = [
        Base.plain,
        Base.othersHooks,
        "{\n\t\"model\": \"opus\",\n\t\"env\": {\n\t\t\"A\": \"1\"\n\t}\n}\n",
        "{\r\n    \"model\": \"opus\",\r\n    \"hooks\": {\r\n        \"Stop\": [\r\n            {\"hooks\": [{\"type\": \"command\", \"command\": \"x\"}]}\r\n        ]\r\n    }\r\n}\r\n",
        #"{"model":"opus"}"#,
        "{ \"model\" : \"opus\"\n ,   \"hooks\":{\"Stop\":[ {\"hooks\":[{\"type\":\"command\",\"command\":\"/bin/mine\"}]} ]}\n}",
        "\n\n  {\n      \"z\": [1, 2.5e3, true, null, {\"deep\": [[]]}],\n      \"a\": \"caf\\u00e9 \\\"quoted\\\" {not a brace} [nor a bracket], \\\\\",\n      \"emoji\": \"\u{1F600}\"\n  }   \n\n",
        "\u{FEFF}{\n  \"model\": \"opus\"\n}\n",
        "{\n  \"hooks\": {\n    \"Notification\": [\n      {\n        \"matcher\": \"idle_prompt\",\n        \"hooks\": [\n          {\n            \"type\": \"command\",\n            \"command\": \"afplay ping.aiff\"\n          }\n        ]\n      }\n    ]\n  }\n}\n",
    ]

    @Test(arguments: unusual)
    func uninstallingAfterInstallingGivesBackTheFileByteForByte(original: String) throws {
        let installed = try Base.install(original)
        #expect(installed != original)
        #expect(try Base.remove(installed) == original)
    }

    @Test(arguments: unusual)
    func installingAddsOurThreeHooksAndChangesNoOtherValue(original: String) throws {
        let before = try Base.object(original)
        let after = try Base.object(try Base.install(original))
        #expect(ClaudeHookSettings.isInstalled(in: after))
        #expect(NSDictionary(dictionary: try ClaudeHookSettings.removing(from: after)).isEqual(to: try ClaudeHookSettings.removing(from: before)))
        let ours = try #require(try ClaudeHookSettings.installing(command: Base.command, into: [:])["hooks"] as? [String: [[String: Any]]])
        let hooks = try #require(after["hooks"] as? [String: [[String: Any]]])
        for (event, groups) in ours {
            let last = try #require(hooks[event]?.last)
            let expected: [String: Any] = try #require(groups.first)
            #expect(NSDictionary(dictionary: last).isEqual(to: expected))
        }
    }

    @Test func aCommandWithQuotesBackslashesAndControlCharactersReadsBackTheSame() throws {
        let command = "\"/Users/a b/peering-hook\" \\ 'x' \t\n\u{1}\u{E9}"
        let installed = try ClaudeHookSettingsEdit.installing(command: command, into: Data(Base.plain.utf8))
        let settings = try #require(JSONSerialization.jsonObject(with: installed) as? [String: Any])
        let groups = try #require((settings["hooks"] as? [String: Any])?["Stop"] as? [[String: Any]])
        let entry = try #require((groups.last?["hooks"] as? [[String: Any]])?.last)
        #expect(entry["command"] as? String == command)
        #expect(entry["timeout"] as? Int == 10)
    }

    /// The earlier installer rewrote the whole file with sorted keys, a space before each colon and, on some systems, escaped slashes.
    @Test func whatAnEarlierBuildWroteIsTakenOutAndTheRestIsLeftAsItStands() throws {
        let entry = { (timeout: Int) in
            """
                      {
                        "command" : "\\"\\/Users\\/a\\/Library\\/Application Support\\/pl.dmq.peering.host\\/peering-hook\\"",
                        "timeout" : \(timeout),
                        "type" : "command"
                      }
            """
        }
        let group = { (timeout: Int) in "      {\n        \"hooks\" : [\n\(entry(timeout))\n        ]\n      }" }
        let earlier = """
            {
              "hooks" : {
                "Notification" : [
            \(group(10))
                ],
                "PermissionRequest" : [
            \(group(600))
                ],
                "Stop" : [
                  {
                    "hooks" : [
                      {
                        "command" : "say done",
                        "type" : "command"
                      }
                    ]
                  },
            \(group(10))
                ]
              },
              "model" : "opus"
            }
            """
        #expect(ClaudeHookSettings.isInstalled(in: try Base.object(earlier)))
        #expect(try Base.remove(earlier) == """
            {
              "hooks" : {
                "Stop" : [
                  {
                    "hooks" : [
                      {
                        "command" : "say done",
                        "type" : "command"
                      }
                    ]
                  }
                ]
              },
              "model" : "opus"
            }
            """)
    }

    @Test(arguments: ["", " \n\t\n"])
    func aFileWithNothingInItBecomesOnlyOurHooks(empty: String) throws {
        let installed = try Base.install(empty)
        #expect(installed.hasPrefix("{\n  \"hooks\": {\n    \"PermissionRequest\": [\n      {\n        \"hooks\": [\n"))
        #expect(installed.hasSuffix("    ]\n  }\n}\n"))
        #expect(Set(try Base.object(installed).keys) == ["hooks"])
        #expect(try Base.remove(installed) == "{}\n")
        #expect(try Base.remove(empty) == empty)
    }

    @Test func anEmptyObjectIsFilledAndEmptiedAgain() throws {
        let installed = try Base.install("{}")
        #expect(ClaudeHookSettings.isInstalled(in: try Base.object(installed)))
        #expect(try Base.remove(installed) == "{}")
    }

    @Test(arguments: [
        "// my settings\n{\n  \"model\": \"opus\"\n}\n",
        "{\n  \"model\": \"opus\" /* default */\n}\n",
        "{\n  \"model\": \"opus\",\n}\n",
        "{ model: 'opus' }",
        "{\"model\": \"opus\"",
    ])
    func aFileThatIsNotStrictJSONIsRefused(text: String) {
        #expect(throws: ClaudeHookSettingsEdit.Failure.notJSON) { try Base.install(text) }
        #expect(throws: ClaudeHookSettingsEdit.Failure.notJSON) { try Base.remove(text) }
    }

    @Test func bytesThatAreNotUTF8AreRefused() {
        let latin1 = Data([0x7B, 0x22, 0x61, 0x22, 0x3A, 0x22, 0xE9, 0x22, 0x7D])
        #expect(throws: ClaudeHookSettingsEdit.Failure.notJSON) {
            try ClaudeHookSettingsEdit.installing(command: Base.command, into: latin1)
        }
    }

    @Test(arguments: ["[1, 2]", "\"text\"", "3", "null"])
    func aFileThatIsNotAnObjectIsRefused(text: String) {
        #expect(throws: ClaudeHookSettingsEdit.Failure.notAnObject) { try Base.install(text) }
        #expect(throws: ClaudeHookSettingsEdit.Failure.notAnObject) { try Base.remove(text) }
    }

    @Test func aShapeItDoesNotKnowIsRefused() {
        #expect(throws: ClaudeHookSettingsEdit.Failure.unexpectedShape("hooks")) { try Base.install(#"{"hooks": "nope"}"#) }
        #expect(throws: ClaudeHookSettingsEdit.Failure.unexpectedShape("hooks")) { try Base.remove(#"{"hooks": ["nope"]}"#) }
        #expect(throws: ClaudeHookSettingsEdit.Failure.unexpectedShape("hooks.Notification")) {
            try Base.install(#"{"hooks": {"Notification": "nope"}}"#)
        }
        #expect(throws: ClaudeHookSettingsEdit.Failure.unexpectedShape("hooks.Stop")) {
            try Base.remove(#"{"hooks": {"Stop": ["nope"]}}"#)
        }
    }

    @Test func aKeyWrittenTwiceIsRefusedBecauseReadersDisagreeOnWhichCounts() {
        #expect(throws: ClaudeHookSettingsEdit.Failure.unexpectedShape("hooks")) {
            try Base.install(#"{"hooks": {}, "model": "opus", "hooks": {"Stop": []}}"#)
        }
        #expect(throws: ClaudeHookSettingsEdit.Failure.unexpectedShape("hooks.Stop")) {
            try Base.install(#"{"hooks": {"Stop": [], "Stop": []}}"#)
        }
    }
}
