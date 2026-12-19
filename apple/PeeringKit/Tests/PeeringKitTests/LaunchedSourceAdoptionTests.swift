import Foundation
import Testing

@testable import PeeringKit

@Suite("The app the Mac switched to for a launch becomes the selected source")
struct LaunchedSourceAdoptionTests {
    @Test func anApplicationPictureWhileALaunchIsPendingIsAdopted() {
        #expect(LaunchedSourceAdoption.adopts(configSourceID: "application:2556", activeSourceID: "display:1", launchPending: true))
    }

    @Test func withoutALaunchPendingTheMacsPictureIsNotTakenAsTheChoice() {
        #expect(!LaunchedSourceAdoption.adopts(configSourceID: "application:2556", activeSourceID: "display:1", launchPending: false))
    }

    @Test func aDisplayPictureIsNeverAdoptedForALaunch() {
        #expect(!LaunchedSourceAdoption.adopts(configSourceID: "display:1", activeSourceID: "application:7", launchPending: true))
    }

    @Test func theSourceAlreadySelectedNeedsNothing() {
        #expect(!LaunchedSourceAdoption.adopts(configSourceID: "application:2556", activeSourceID: "application:2556", launchPending: true))
    }

    @Test func pendingLaunchesReportWhetherAnyAreStillWaited() {
        var launches = PendingLaunches()
        let now = Date()
        #expect(!launches.hasPending(at: now))
        launches.begin("com.apple.dt.Xcode", at: now)
        #expect(launches.hasPending(at: now.addingTimeInterval(1)))
        #expect(!launches.hasPending(at: now.addingTimeInterval(PendingLaunches.timeout + 1)))
    }
}
