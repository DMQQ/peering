import Foundation

/// Where this Mac's power is coming from right now.
public struct PowerSourceReading: Sendable, Equatable {
    public enum Supply: Sendable, Equatable {
        /// Plugged in, whether or not the battery is still filling.
        case adapter
        case battery
    }

    public let supply: Supply
    /// Nil on a Mac with no battery.
    public let batteryPercent: Int?
    public let isCharging: Bool

    public init(supply: Supply, batteryPercent: Int?, isCharging: Bool) {
        self.supply = supply
        self.batteryPercent = batteryPercent
        self.isCharging = isCharging
    }

    /// A desktop Mac, or a reading that could not be taken: treated as plugged in, since a Mac that cannot run down has nothing to protect.
    public static let mains = PowerSourceReading(supply: .adapter, batteryPercent: nil, isCharging: false)
}

/// Whether the keep-awake switches may hold the Mac awake on its current power.
public enum KeepAwakePowerPolicy {
    public static func allowsHolding(_ reading: PowerSourceReading, allowedOnBattery: Bool) -> Bool {
        switch reading.supply {
        case .adapter: true
        case .battery: allowedOnBattery
        }
    }
}
