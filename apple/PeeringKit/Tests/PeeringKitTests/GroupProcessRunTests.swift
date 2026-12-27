import Foundation
import PeeringKit
import Testing

/// The run-to-completion helper, on harmless commands with fixed arguments. Each runs in its own process group.
struct GroupProcessRunTests {
    private func run(
        _ executable: String, _ arguments: [String], limit: Int = 64 * 1024, timeout: TimeInterval = 20,
        shouldAbort: (@Sendable () -> Bool)? = nil
    ) -> GroupProcess.Result? {
        GroupProcess.run(
            executable: executable, arguments: arguments, directory: URL(fileURLWithPath: "/"), environment: [:],
            outputLimit: limit, timeout: timeout, shouldAbort: shouldAbort
        )
    }

    /// About three seconds of a line every hundredth of one, so a run that is not stopped ends by itself.
    private static let steadyTalker = "i=0; while [ $i -lt 300 ]; do echo line; /bin/sleep 0.01; i=$((i+1)); done"

    @Test func whatACommandPrintedComesBackWithItsStatus() throws {
        let result = try #require(run("/bin/echo", ["two words"]))
        #expect(String(decoding: result.output, as: UTF8.self) == "two words\n")
        #expect(result.status == 0)
        #expect(!result.timedOut)
        #expect(!result.stopped)
    }

    @Test func aFailingCommandReportsItsExitCode() throws {
        let result = try #require(run("/bin/sh", ["-c", "exit 3"]))
        #expect(result.status == 3)
        #expect(!result.stopped)
    }

    @Test func aCommandThatCannotStartIsNil() {
        #expect(run("/nonexistent/peering-test-command", []) == nil)
    }

    @Test func outputPastTheCapStopsTheCommandAndKeepsTheCapOnly() throws {
        let result = try #require(run("/bin/sh", ["-c", "while :; do echo 0123456789abcdef; done"], limit: 4096))
        #expect(result.stopped)
        #expect(!result.timedOut)
        #expect(result.output.count == 4096)
    }

    @Test func aSilentCommandPastItsTimeoutIsKilled() throws {
        let result = try #require(run("/bin/sleep", ["30"], timeout: 0.2))
        #expect(result.timedOut)
        #expect(result.status == 128 + SIGTERM)
    }

    @Test func aCommandThatKeepsPrintingIsStillStoppedAtItsTimeout() throws {
        let result = try #require(run("/bin/sh", ["-c", Self.steadyTalker], timeout: 0.3))
        #expect(result.timedOut)
    }

    @Test func aCommandThatKeepsPrintingIsStillStoppedWhenAsked() throws {
        let ran = run("/bin/sh", ["-c", Self.steadyTalker], shouldAbort: { true })
        let result = try #require(ran)
        #expect(result.stopped)
        #expect(result.output.count < 300 * 5)
    }

    private final class Requests: @unchecked Sendable {
        private let lock = NSLock()
        private var latest = LatestRequest<String>()  // guarded by lock
        func begin() -> LatestRequest<String>.Token { lock.withLock { latest.begin(for: "phone") } }
        func isNewest(_ token: LatestRequest<String>.Token) -> Bool { lock.withLock { latest.isNewest(token, for: "phone") } }
    }

    @Test func aNewerRequestKillsTheCommandOfTheOlderOne() throws {
        let requests = Requests()
        let older = requests.begin()
        _ = requests.begin()
        let ran = run("/bin/sleep", ["30"], shouldAbort: { !requests.isNewest(older) })
        let result = try #require(ran)
        #expect(result.stopped)
        #expect(!result.timedOut)
        #expect(result.status == 128 + SIGTERM)
    }

    @Test func theNewestRequestRunsToItsEnd() throws {
        let requests = Requests()
        _ = requests.begin()
        let newest = requests.begin()
        let ran = run("/bin/echo", ["found"], shouldAbort: { !requests.isNewest(newest) })
        let result = try #require(ran)
        #expect(!result.stopped)
        #expect(String(decoding: result.output, as: UTF8.self) == "found\n")
    }
}
