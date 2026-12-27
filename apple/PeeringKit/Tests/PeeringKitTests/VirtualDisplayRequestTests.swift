import CoreGraphics
import Testing

@testable import PeeringKit

struct VirtualDisplayRequestTests {
    @Test func aSizeInsideTheLimitsIsKeptAsAsked() {
        #expect(VirtualDisplayRequest.size(width: 1170, height: 2532) == CGSize(width: 1170, height: 2532))
    }

    @Test func eachSideIsHeldInsideTheLimitsOnItsOwn() {
        #expect(VirtualDisplayRequest.size(width: 10, height: 9000) == CGSize(width: 200, height: 3000))
        #expect(VirtualDisplayRequest.size(width: -5, height: 0) == CGSize(width: 200, height: 200))
        #expect(VirtualDisplayRequest.size(width: 200, height: 3000) == CGSize(width: 200, height: 3000))
    }

    @Test func aNameIsTrimmedAndCutToLength() {
        #expect(VirtualDisplayRequest.cleanedName("  Desk \n") == "Desk")
        #expect(VirtualDisplayRequest.cleanedName(String(repeating: "a", count: 200)).count == 80)
    }

    @Test func aNameOfNothingButSpaceCleansToNothing() {
        #expect(VirtualDisplayRequest.cleanedName(" \n\t ").isEmpty)
        #expect(VirtualDisplayRequest.cleanedName("").isEmpty)
    }

    @Test func aNewDisplayWithNoUsableNameIsNamedAfterItsSerial() {
        #expect(VirtualDisplayRequest.name("   ", serial: 3) == "Peering Display 3")
        #expect(VirtualDisplayRequest.name("Desk", serial: 3) == "Desk")
    }
}
