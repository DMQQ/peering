import CoreGraphics
import PeeringKit
import Testing

struct LandscapeSideInsetsTests {
    private func insets(housingIsTrailing: Bool) -> LandscapeSideInsets {
        LandscapeSideInsets(safeLeading: 62, safeTrailing: 62, housingIsTrailing: housingIsTrailing, railWidth: 54, gap: 8, edgeGap: 16)
    }

    @Test func theTrailingRailMovesToTheEdgeWhenTheHousingIsOnTheOtherSide() {
        let result = insets(housingIsTrailing: false)
        #expect(result.trailingRailOutset == CGFloat(62))
        #expect(result.leading == CGFloat(132))
        #expect(result.trailing == CGFloat(78))
        #expect(result.trailingRailPadding == CGFloat(16))
    }

    @Test func theTrailingRailStaysInsideTheSafeAreaUnderTheHousing() {
        let result = insets(housingIsTrailing: true)
        #expect(result.trailingRailOutset == CGFloat(0))
        #expect(result.leading == result.trailing)
    }

    @Test func aTallPictureStaysCentredOnTheScreen() {
        let sides = insets(housingIsTrailing: false).around(pictureSize: CGSize(width: 900, height: 1600), screen: CGSize(width: 874, height: 402))
        #expect(sides.leading == CGFloat(132))
        #expect(sides.trailing == CGFloat(132))
    }

    @Test func aWidePictureUsesAllTheRoomBetweenTheRails() {
        let sides = insets(housingIsTrailing: false).around(pictureSize: CGSize(width: 1600, height: 900), screen: CGSize(width: 874, height: 402))
        #expect(sides.leading == CGFloat(132))
        #expect(sides.trailing == CGFloat(78))
    }
}
