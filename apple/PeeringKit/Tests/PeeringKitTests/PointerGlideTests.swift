import CoreGraphics
import Testing
@testable import PeeringKit

@Suite("The Mac's pointer gliding to where the phone puts it")
struct PointerGlideTests {
    private static let tick = 1.0 / 120

    @Test("one far place is reached in several steps, always forward and never past it")
    func reachesTheTargetWithoutOvershoot() {
        var glide = PointerGlide(from: .zero, to: CGPoint(x: 100, y: 0))
        var seen: [CGFloat] = []
        while glide.isMoving, seen.count < 100 {
            glide.step(by: Self.tick)
            seen.append(glide.position.x)
        }
        #expect(glide.position == CGPoint(x: 100, y: 0))
        #expect(seen.count > 2)
        #expect(seen.count <= 12, "Took \(seen.count) steps, longer than a tenth of a second")
        #expect(zip(seen, seen.dropFirst()).allSatisfy { $0 < $1 })
    }

    @Test("places that arrive unevenly come out in steadier steps than they came in")
    func evensOutJitter() {
        // A steady drag of 10 pt a sample, delivered in pairs: nothing, then two at once.
        var glide = PointerGlide(from: .zero, to: .zero)
        var steps: [CGFloat] = []
        for tick in 0..<80 {
            if tick % 4 == 0 { glide.aim(at: CGPoint(x: CGFloat(tick / 4 + 1) * 20, y: 0)) }
            let before = glide.position.x
            glide.step(by: Self.tick)
            steps.append(glide.position.x - before)
        }
        let settled = steps.dropFirst(20)
        #expect((settled.max() ?? 0) < 12, "Jumping would take one step of 20")
        #expect((settled.min() ?? 0) > 0, "Jumping would stand still between samples")
    }

    @Test("a new place on the way turns the pointer there from where it is")
    func turnsWithoutJumping() {
        var glide = PointerGlide(from: .zero, to: CGPoint(x: 100, y: 0))
        glide.step(by: Self.tick)
        let turned = glide.position
        glide.aim(at: CGPoint(x: 0, y: 100))
        #expect(glide.position == turned)
        glide.step(by: Self.tick)
        #expect(glide.position.x < turned.x)
        #expect(glide.position.y > 0)
    }

    @Test("one late step covers what two on time would")
    func aLateTimerCatchesUp() {
        var onTime = PointerGlide(from: .zero, to: CGPoint(x: 300, y: 80))
        var late = onTime
        onTime.step(by: Self.tick)
        onTime.step(by: Self.tick)
        late.step(by: Self.tick * 2)
        #expect(abs(onTime.position.x - late.position.x) < 0.001)
        #expect(abs(onTime.position.y - late.position.y) < 0.001)
    }

    @Test("a clock that went backwards moves nothing")
    func negativeTimeMovesNothing() {
        var glide = PointerGlide(from: .zero, to: CGPoint(x: 100, y: 0))
        glide.step(by: -1)
        #expect(glide.position == .zero)
    }
}
