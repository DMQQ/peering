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

    @Test("a window taller than the display is shortened to it and placed at its top")
    func aTooTallWindowIsShortened() {
        let window = CGRect(x: 100, y: 200, width: 400, height: 900)
        #expect(WindowFit.fitted(window, into: display) == CGRect(x: 100, y: 38, width: 400, height: 562))
    }

    @Test("a window off the left or top edge is brought in, keeping its size")
    func aWindowOffTheLeadingEdgesComesIn() {
        let window = CGRect(x: -80, y: -20, width: 300, height: 200)
        #expect(WindowFit.fitted(window, into: display) == CGRect(x: 0, y: 38, width: 300, height: 200))
    }

    @Test("a window exactly the display's size and place already fits")
    func aWindowTheSizeOfTheDisplayFits() {
        #expect(WindowFit.fitted(display, into: display) == nil)
    }

    @Test("a window off the right edge moves left rather than shrinking")
    func aWindowOffTheRightMovesLeft() {
        let window = CGRect(x: 800, y: 100, width: 400, height: 200)
        #expect(WindowFit.fitted(window, into: display) == CGRect(x: 560, y: 100, width: 400, height: 200))
    }
}
