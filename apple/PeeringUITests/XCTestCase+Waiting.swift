//
//  XCTestCase+Waiting.swift
//  PeeringUITests
//
//  Waiting on what the screen shows, for a condition no single element's existence can state.
//

import XCTest

extension XCTestCase {
    /// Polls until the condition holds. Each read of the screen takes long enough that nothing waits in between.
    @MainActor
    func wait(_ timeout: TimeInterval = 5, until condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            if Date() >= deadline { return false }
        }
        return true
    }

    @MainActor
    func isReachable(_ element: XCUIElement) -> Bool {
        element.exists && element.isHittable
    }

    /// The one a finger can reach, of the elements sharing a label. The sideways screen keeps an unseen copy of the stick's mouse for the walkthrough under the labels of the real controls, and this tree lists it although the app marks it hidden from accessibility.
    @MainActor
    func reachable(_ query: XCUIElementQuery) -> XCUIElement? {
        query.allElementsBoundByIndex.first { $0.isHittable }
    }
}
