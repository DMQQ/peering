import Testing
@testable import PeeringKit

struct LANSessionKeptOnPathChangeTests {
    private func path(_ interfaces: Set<NetworkPathSnapshot.Interface>, satisfied: Bool = true) -> NetworkPathSnapshot {
        NetworkPathSnapshot(isSatisfied: satisfied, interfaces: interfaces)
    }

    @Test func cellularAppearingBesideWiFiLeavesTheLANAlone() {
        #expect(LANUpgradePolicy.leavesLANAlone(from: path([.wifi]), to: path([.wifi, .cellular])))
    }

    @Test func aVPNInterfaceTogglingLeavesTheLANAlone() {
        #expect(LANUpgradePolicy.leavesLANAlone(from: path([.wifi, .other]), to: path([.wifi])))
    }

    @Test func wiFiGoingAwayMovesTheLAN() {
        #expect(!LANUpgradePolicy.leavesLANAlone(from: path([.wifi]), to: path([.cellular])))
    }

    @Test func aCableJoiningWiFiMovesTheLAN() {
        #expect(!LANUpgradePolicy.leavesLANAlone(from: path([.wifi]), to: path([.wifi, .wired])))
    }

    @Test func anUnusablePathNeverLeavesTheLANAlone() {
        #expect(!LANUpgradePolicy.leavesLANAlone(from: path([.wifi]), to: path([.wifi], satisfied: false)))
        #expect(!LANUpgradePolicy.leavesLANAlone(from: path([.wifi], satisfied: false), to: path([.wifi])))
    }

    @Test func aSessionNotOnWiFiOrCableHasNoLANToLeaveAlone() {
        #expect(!LANUpgradePolicy.leavesLANAlone(from: path([.cellular]), to: path([.cellular, .other])))
    }
}
