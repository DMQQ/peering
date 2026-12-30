//
//  ObservationForwardingTests.swift
//  PeeringKitTests
//

import Foundation
import Observation
import XCTest
@testable import PeeringKit

/// SessionModel forwards per-Mac state through computed properties to the active session. If Observation did not
/// track nested reads through them, screens would draw once and never update. The app target cannot run tests (see AGENTS.md).
final class ObservationForwardingTests: XCTestCase {

    @Observable
    @MainActor
    final class Child {
        let id = UUID()
        var phase: String = "idle"
    }

    @Observable
    @MainActor
    final class Container {
        var children: [Child] = []
        var activeChildID: UUID?

        var activeChild: Child? {
            guard let activeChildID else { return nil }
            return children.first { $0.id == activeChildID }
        }

        var phase: String {
            get { activeChild?.phase ?? "idle" }
            set { activeChild?.phase = newValue }
        }
    }

    @MainActor
    private func makeContainer() -> (Container, Child) {
        let container = Container()
        let child = Child()
        container.children = [child]
        container.activeChildID = child.id
        return (container, child)
    }
}
