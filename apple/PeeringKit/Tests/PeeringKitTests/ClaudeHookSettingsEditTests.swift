import Foundation
import Testing
@testable import PeeringKit

/// The settings file as text: what an install and an uninstall change, and that nothing else moves.
struct ClaudeHookSettingsEditTests {
    static let command = "\"/Users/a/Library/Application Support/pl.dmq.peering.host/peering-hook\""
    static let commandInFile = #""\"/Users/a/Library/Application Support/pl.dmq.peering.host/peering-hook\"""#

    static func install(_ text: String) throws -> String {
        String(decoding: try ClaudeHookSettingsEdit.installing(command: command, into: Data(text.utf8)), as: UTF8.self)
    }

    static func remove(_ text: String) throws -> String {
        String(decoding: try ClaudeHookSettingsEdit.removing(from: Data(text.utf8)), as: UTF8.self)
    }

    static func object(_ text: String) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
    }

    static let plain = """
        {
          "model": "opus",
          "permissions": {
            "allow": ["Bash(ls:*)"]
          }
        }

        """

    @Test func installingAddsOneMemberAndLeavesEveryOtherByte() throws {
        #expect(try Self.install(Self.plain) == """
            {
              "model": "opus",
              "permissions": {
                "allow": ["Bash(ls:*)"]
              },
              "hooks": {
                "PermissionRequest": [
                  {
                    "hooks": [
                      {
                        "type": "command",
                        "command": \(Self.commandInFile),
                        "timeout": 600
                      }
                    ]
                  }
                ],
                "Notification": [
                  {
                    "matcher": "elicitation_dialog",
                    "hooks": [
                      {
                        "type": "command",
                        "command": \(Self.commandInFile),
                        "timeout": 10
                      }
                    ]
                  }
                ],
                "Stop": [
                  {
                    "hooks": [
                      {
                        "type": "command",
                        "command": \(Self.commandInFile),
                        "timeout": 10
                      }
                    ]
                  }
                ]
              }
            }

            """)
    }

    @Test func aFileOnOneLineStaysOnOneLine() throws {
        let entry = { (timeout: Int) in #"{"type":"command","command":\#(Self.commandInFile),"timeout":\#(timeout)}"# }
        #expect(try Self.install(#"{"model":"opus"}"#) == #"{"model":"opus","hooks":{"PermissionRequest":[{"hooks":[\#(entry(600))]}],"#
            + #""Notification":[{"matcher":"elicitation_dialog","hooks":[\#(entry(10))]}],"Stop":[{"hooks":[\#(entry(10))]}]}}"#)
    }

    static let othersHooks = """
        {
            "hooks": {
                "PreToolUse": [
                    { "matcher": "Bash", "hooks": [ { "type": "command", "command": "/usr/local/bin/audit" } ] }
                ],
                "Stop": [
                    {
                        "hooks": [
                            { "type": "command", "command": "say done" }
                        ]
                    }
                ]
            },
            "model": "opus"
        }

        """

    @Test func installingNextToOtherPeoplesHooksAppendsAndKeepsTheirsAsWritten() throws {
        let installed = try Self.install(Self.othersHooks)
        #expect(installed.hasPrefix("""
            {
                "hooks": {
                    "PreToolUse": [
                        { "matcher": "Bash", "hooks": [ { "type": "command", "command": "/usr/local/bin/audit" } ] }
                    ],
                    "Stop": [
                        {
                            "hooks": [
                                { "type": "command", "command": "say done" }
                            ]
                        },
                        {
                            "hooks": [
                                {
                                    "type": "command",
                                    "command": \(Self.commandInFile),
                                    "timeout": 10
                                }
                            ]
                        }
                    ],
                    "PermissionRequest": [
            """))
        #expect(installed.hasSuffix("        ]\n    },\n    \"model\": \"opus\"\n}\n"))
        let hooks = try #require(try Self.object(installed)["hooks"] as? [String: [[String: Any]]])
        #expect(hooks["PreToolUse"]?.count == 1)
        #expect(hooks["Stop"]?.count == 2)
        #expect(hooks["PermissionRequest"]?.count == 1)
        #expect(hooks["Notification"]?.first?["matcher"] as? String == "elicitation_dialog")
        #expect(ClaudeHookSettings.isInstalled(in: try Self.object(installed)))
    }

    @Test func installingAgainChangesNothing() throws {
        for original in [Self.plain, Self.othersHooks, ""] {
            let once = try Self.install(original)
            #expect(once != original)
            #expect(try Self.install(once) == once)
        }
    }

    @Test func anOlderEntryOfOursIsReplacedAndNotDuplicated() throws {
        let stale = """
            {
              "hooks": {
                "PermissionRequest": [
                  { "hooks": [{ "type": "command", "command": "/old/place/peering-hook", "timeout": 60 }] },
                  { "hooks": [{ "type": "command", "command": "/usr/local/bin/mine" }] }
                ]
              }
            }

            """
        let installed = try Self.install(stale)
        #expect(!installed.contains("/old/place/peering-hook"))
        #expect(installed.contains(#"      { "hooks": [{ "type": "command", "command": "/usr/local/bin/mine" }] }"#))
        let groups = try #require((try Self.object(installed)["hooks"] as? [String: Any])?["PermissionRequest"] as? [[String: Any]])
        let commands = groups.flatMap { ($0["hooks"] as? [[String: Any]] ?? []).compactMap { $0["command"] as? String } }
        #expect(commands == ["/usr/local/bin/mine", Self.command])
        #expect(try Self.remove(installed) == stale.replacingOccurrences(
            of: #"      { "hooks": [{ "type": "command", "command": "/old/place/peering-hook", "timeout": 60 }] },\#n"#, with: ""
        ))
    }

    @Test func removingTakesOnlyOurEntryOutOfAGroupSharedWithOthers() throws {
        let shared = """
            {
              "hooks": {
                "Stop": [
                  {
                    "hooks": [
                      { "type": "command", "command": "say done" },
                      { "type": "command", "command": \(Self.commandInFile), "timeout": 10 }
                    ]
                  }
                ]
              }
            }
            """
        #expect(try Self.remove(shared) == """
            {
              "hooks": {
                "Stop": [
                  {
                    "hooks": [
                      { "type": "command", "command": "say done" }
                    ]
                  }
                ]
              }
            }
            """)
    }

    @Test func removingOurEntryFromTheFrontKeepsTheOnesBehindIt() throws {
        let ours = #"{"type":"command","command":\#(Self.commandInFile)}"#
        let text = #"{"hooks":{"Stop":[{"hooks":[\#(ours), {"type":"command","command":"say done"}]}]}}"#
        #expect(try Self.remove(text) == #"{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"say done"}]}]}}"#)
    }

    @Test func removingWhenNothingIsOursReturnsTheSameBytes() throws {
        let untouched = """
            {"hooks": {"PreToolUse": [], "Stop": [{"hooks": []}, {"matcher": "x"}]},
             "note": "mentions /peering-hook outside any hook"}
            """
        #expect(try Self.remove(untouched) == untouched)
        #expect(try Self.remove(Self.plain) == Self.plain)
        #expect(try Self.remove(Self.othersHooks) == Self.othersHooks)
    }

    @Test func emptyThingsThatWereNotOursSurviveAnInstallAndAnUninstall() throws {
        let original = """
            {
              "hooks": {
                "PreToolUse": [],
                "Stop": [
                  { "hooks": [] }
                ]
              }
            }
            """
        let installed = try Self.install(original)
        #expect(installed.contains(#"    "PreToolUse": [],"#))
        #expect(installed.contains(#"      { "hooks": [] },"#))
        #expect(try Self.remove(installed) == original)
    }
}
