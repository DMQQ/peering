import Foundation

/// How far along a connection looks, from the four steps it really has: reaching the Mac, securing, waiting for the picture, the picture arrived.
///
/// Each step sets a floor. While a step is pending the figure creeps toward a ceiling short of the next floor, so a slow step never looks frozen and never claims the next one. Only the last step reaches 1.
public enum ConnectProgress {
    /// Where each step starts.
    static let floors: [Double] = [0.08, 0.38, 0.68, 1]
    /// How much of the way to the next floor a pending step may cover.
    static let creepShare = 0.7
    /// Seconds for a pending step to cover about two thirds of its creep.
    static let creepSeconds = 1.5

    public static func fraction(stage: Int, secondsInStage: Double) -> Double {
        let stage = min(max(stage, 0), floors.count - 1)
        guard stage < floors.count - 1 else { return 1 }
        let floor = floors[stage]
        let ceiling = floor + creepShare * (floors[stage + 1] - floor)
        return floor + (ceiling - floor) * (1 - exp(-max(secondsInStage, 0) / creepSeconds))
    }
}
