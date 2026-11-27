import Foundation
import Testing
@testable import PeeringKit

struct LANUpgradeLedgerTests {
    private let start = Date(timeIntervalSince1970: 1_000_000)

    @Test func aFreshMacMayBeTried() {
        #expect(LANUpgradeLedger().mayTry(hostID: "mac", path: .relay, now: start))
    }

    @Test func claimingSpendsTheCooldown() {
        var ledger = LANUpgradeLedger()
        let first = ledger.claim(hostID: "mac", path: .relay, now: start)
        let tooSoon = ledger.claim(hostID: "mac", path: .relay, now: start.addingTimeInterval(10))
        let afterCooldown = ledger.claim(hostID: "mac", path: .relay, now: start.addingTimeInterval(LANUpgradePolicy.cooldownSeconds))
        #expect(first)
        #expect(!tooSoon)
        #expect(afterCooldown)
    }

    @Test func theCapStopsAMacThatNeverAnswers() {
        var ledger = LANUpgradeLedger()
        var now = start
        for _ in 0..<LANUpgradePolicy.maxAttemptsPerNetwork {
            let claimed = ledger.claim(hostID: "mac", path: .relay, now: now)
            #expect(claimed)
            now.addTimeInterval(LANUpgradePolicy.cooldownSeconds)
        }
        #expect(!ledger.mayTry(hostID: "mac", path: .relay, now: now.addingTimeInterval(10_000)))
    }

    @Test func reachingTheLANGivesTheAttemptsBack() {
        var ledger = LANUpgradeLedger()
        var now = start
        for _ in 0..<LANUpgradePolicy.maxAttemptsPerNetwork {
            _ = ledger.claim(hostID: "mac", path: .relay, now: now)
            now.addTimeInterval(LANUpgradePolicy.cooldownSeconds)
        }
        ledger.reachedLAN(hostID: "mac")
        #expect(ledger.mayTry(hostID: "mac", path: .relay, now: now))
    }

    @Test func reachingTheLANForgetsOnlyThatMac() {
        var ledger = LANUpgradeLedger()
        _ = ledger.claim(hostID: "one", path: .relay, now: start)
        _ = ledger.claim(hostID: "two", path: .relay, now: start)
        ledger.reachedLAN(hostID: "one")
        #expect(!ledger.mayTry(hostID: "two", path: .relay, now: start.addingTimeInterval(1)))
    }

    @Test func aNewNetworkClearsTheCountButNotTheCooldown() {
        var ledger = LANUpgradeLedger()
        var now = start
        for _ in 0..<LANUpgradePolicy.maxAttemptsPerNetwork {
            _ = ledger.claim(hostID: "mac", path: .relay, now: now)
            now.addTimeInterval(LANUpgradePolicy.cooldownSeconds)
        }
        ledger.networkChanged()
        #expect(ledger.mayTry(hostID: "mac", path: .relay, now: now))
    }
}
