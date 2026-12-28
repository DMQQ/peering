import Testing

@testable import PeeringKit

@Suite("A quit gives up its claim on the sleep setting only when nothing can turn it on after the restore")
struct QuitSleepRestoreTests {
    @Test func theClaimIsGivenUpOnceTheSettingIsOffAndNoChangeIsStillRunning() {
        #expect(QuitSleepRestore.givesUpClaim(restored: true, changesDrained: true))
    }

    /// A turn-on that outlived the quit's wait lands after the restore. With the claim kept the next launch finds the setting on and its own, and goes on managing it.
    @Test func theClaimIsKeptWhileAChangeBegunBeforeTheQuitIsStillRunning() {
        #expect(!QuitSleepRestore.givesUpClaim(restored: true, changesDrained: false))
    }

    @Test func theClaimIsKeptWhenTheRestoreFailed() {
        #expect(!QuitSleepRestore.givesUpClaim(restored: false, changesDrained: true))
        #expect(!QuitSleepRestore.givesUpClaim(restored: false, changesDrained: false))
    }
}
