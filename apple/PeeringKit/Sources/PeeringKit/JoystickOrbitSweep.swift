import CoreGraphics
import Foundation

/// How far round the stick a drag from the folded orbit key has travelled, as a number of keys opened.
public enum JoystickOrbitSweep {
    /// `angles` in degrees counterclockwise from the right, the folded key first; `translation` in screen points, y down.
    public static func revealedCount(angles: [Double], radius: CGFloat, translation: CGSize) -> Int {
        guard let start = angles.first, angles.count > 1 else { return angles.count }
        let startRadians = start * .pi / 180
        let x = radius * cos(startRadians) + translation.width
        let y = -radius * sin(startRadians) - translation.height
        let finger = atan2(y, x) * 180 / .pi
        let direction: Double = angles[1] > start ? 1 : -1
        let swept = normalized((finger - start) * direction)
        return 1 + angles.dropFirst().filter { normalized(($0 - start) * direction) <= swept + 12 }.count
    }

    /// Into -180...180, so a finger just short of the start reads as a small negative sweep rather than nearly a full turn.
    private static func normalized(_ degrees: Double) -> Double {
        var value = degrees.truncatingRemainder(dividingBy: 360)
        if value > 180 { value -= 360 }
        if value < -180 { value += 360 }
        return value
    }
}
