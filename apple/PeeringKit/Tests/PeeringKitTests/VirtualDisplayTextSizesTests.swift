import CoreGraphics
import Testing
@testable import PeeringKit

struct VirtualDisplayTextSizesTests {
    private let phone = CGSize(width: 1290, height: 2796)

    @Test func noStepIsTheDisplayAsMade() {
        #expect(VirtualDisplayTextSizes.size(of: phone, step: 0) == phone)
    }

    @Test func eachStepHasFewerPixelsOfTheSameShapeWithEvenSides() {
        var previous = phone
        for step in 1...VirtualDisplayTextSizes.stepCount {
            let size = VirtualDisplayTextSizes.size(of: phone, step: step)
            #expect(size.width < previous.width)
            #expect(abs(size.width / size.height - phone.width / phone.height) < 0.002)
            #expect(size.width.truncatingRemainder(dividingBy: 2) == 0)
            #expect(size.height.truncatingRemainder(dividingBy: 2) == 0)
            previous = size
        }
    }

    @Test func aStepPastTheLastStaysOnTheLast() {
        let last = VirtualDisplayTextSizes.size(of: phone, step: VirtualDisplayTextSizes.stepCount)
        #expect(VirtualDisplayTextSizes.size(of: phone, step: 99) == last)
    }
}
