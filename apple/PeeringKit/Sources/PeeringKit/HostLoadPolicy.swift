import Foundation

/// What the Mac running the host is doing besides streaming, and the frame rate it can afford. Pure: the host reads the system and hands the facts in.
public enum HostLoadPolicy {
    public enum Thermal: Int, Sendable, Comparable {
        case nominal, fair, serious, critical

        public static func < (lhs: Thermal, rhs: Thermal) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    public struct Conditions: Equatable, Sendable {
        public var thermal: Thermal
        public var onBattery: Bool
        public var lowPowerMode: Bool

        public init(thermal: Thermal = .nominal, onBattery: Bool = false, lowPowerMode: Bool = false) {
            self.thermal = thermal
            self.onBattery = onBattery
            self.lowPowerMode = lowPowerMode
        }
    }

    public static let batteryFramesPerSecond = 30
    public static let criticalFramesPerSecond = 24

    /// The most frames a second the picture may ask of this Mac, or nil for no limit. A Mac off its charger or in Low Power Mode spends its battery on every frame, and a hot one is slowed by the system anyway, so a steady lower rate beats a throttled higher one.
    public static func framesPerSecondCap(_ conditions: Conditions) -> Int? {
        var caps: [Int] = []
        if conditions.onBattery || conditions.lowPowerMode { caps.append(batteryFramesPerSecond) }
        switch conditions.thermal {
        case .nominal, .fair: break
        case .serious: caps.append(batteryFramesPerSecond)
        case .critical: caps.append(criticalFramesPerSecond)
        }
        return caps.min()
    }

    /// The tighter of two limits, where nil is no limit.
    public static func tighter(_ first: Int?, _ second: Int?) -> Int? {
        switch (first, second) {
        case let (first?, second?): min(first, second)
        case let (first?, nil): first
        case let (nil, second?): second
        case (nil, nil): nil
        }
    }
}
