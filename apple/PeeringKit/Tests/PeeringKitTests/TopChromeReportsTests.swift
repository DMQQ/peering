import CoreGraphics
import Foundation
import Testing

@testable import PeeringKit

@Suite("Which screen's top chrome a notice keeps clear of")
struct TopChromeReportsTests {
    private let picture = UUID()
    private let hub = UUID()
    private let bar = CGRect(x: 60, y: 62, width: 280, height: 56)
    private let navigationBar = CGRect(x: 0, y: 0, width: 402, height: 106)

    @Test("with no screen reporting there is nothing to keep clear of")
    func nothingReported() {
        let reports = TopChromeReports()
        #expect(reports.frames.isEmpty)
        #expect(reports.isOverPicture == false)
    }

    @Test("a pushed screen takes over when it shows before the one under it hides")
    func pushedScreenShowsFirst() {
        var reports = TopChromeReports()
        reports.show(picture, frames: [bar], isOverPicture: true)
        reports.show(hub, frames: [navigationBar], isOverPicture: false)
        reports.hide(picture)
        #expect(reports.frames == [navigationBar])
        #expect(reports.isOverPicture == false)
    }

    @Test("a pushed screen takes over when the one under it hides first")
    func coveredScreenHidesFirst() {
        var reports = TopChromeReports()
        reports.show(picture, frames: [bar], isOverPicture: true)
        reports.hide(picture)
        reports.show(hub, frames: [navigationBar], isOverPicture: false)
        #expect(reports.frames == [navigationBar])
    }

    @Test("a screen laid over a living one wins, and gives the place back when it goes")
    func overlayOverALivingScreen() {
        var reports = TopChromeReports()
        reports.show(picture, frames: [bar], isOverPicture: true)
        reports.show(hub, frames: [navigationBar], isOverPicture: false)
        #expect(reports.frames == [navigationBar])
        reports.hide(hub)
        #expect(reports.frames == [bar])
        #expect(reports.isOverPicture)
    }

    @Test("chrome moving on the screen underneath does not bring that screen to the front")
    func movingUnderneathKeepsItsPlace() {
        var reports = TopChromeReports()
        reports.show(picture, frames: [bar], isOverPicture: true)
        reports.show(hub, frames: [navigationBar], isOverPicture: false)
        reports.update(picture, frames: [bar.offsetBy(dx: 0, dy: 40)])
        reports.show(picture, frames: [bar.offsetBy(dx: 0, dy: 40)], isOverPicture: true)
        #expect(reports.frames == [navigationBar])
        reports.hide(hub)
        #expect(reports.frames == [bar.offsetBy(dx: 0, dy: 40)])
    }

    @Test("a showing screen with no chrome yet hides the chrome of the one under it")
    func showingScreenWithNoChrome() {
        var reports = TopChromeReports()
        reports.show(picture, frames: [bar], isOverPicture: true)
        reports.show(hub, frames: [], isOverPicture: false)
        #expect(reports.frames.isEmpty)
        reports.update(hub, frames: [navigationBar])
        #expect(reports.frames == [navigationBar])
    }

    @Test("a screen that has gone cannot report again until it shows")
    func hiddenScreenIsNotHeard() {
        var reports = TopChromeReports()
        reports.show(hub, frames: [navigationBar], isOverPicture: false)
        reports.show(picture, frames: [bar], isOverPicture: true)
        reports.hide(picture)
        reports.update(picture, frames: [bar])
        #expect(reports.frames == [navigationBar])
    }
}
