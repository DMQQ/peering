import CoreGraphics
import Testing

@testable import PeeringKit

@Suite("Fitting a window into a smaller display")
struct WindowFitTests {
    private let display = CGRect(x: 0, y: 38, width: 960, height: 562)

    @Test("a window wider than the display is narrowed to it, which is the case macOS leaves alone")
    func aTooWideWindowIsNarrowed() {
        let window = CGRect(x: 40, y: 100, width: 1920, height: 400)
        #expect(WindowFit.fitted(window, into: display) == CGRect(x: 0, y: 100, width: 960, height: 400))
    }

    @Test("a window hanging off the bottom edge is moved up, keeping its size")
    func aWindowOffTheBottomMovesUp() {
        let window = CGRect(x: 100, y: 400, width: 500, height: 400)
        #expect(WindowFit.fitted(window, into: display) == CGRect(x: 100, y: 200, width: 500, height: 400))
    }

    @Test("a window that already fits is left alone")
    func aFittingWindowIsLeftAlone() {
        #expect(WindowFit.fitted(CGRect(x: 100, y: 100, width: 500, height: 300), into: display) == nil)
    }
}
