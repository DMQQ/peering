import Foundation
import IOKit.ps
import PeeringKit

/// Reads the Mac's power source and calls back when it changes (a cable in or out, a battery filling up).
final class PowerSourceMonitor: @unchecked Sendable {
    // Set once in init and never changed, so it needs no lock. `runLoopSource` is touched only from the main thread.
    private let onChange: @Sendable () -> Void
    private var runLoopSource: CFRunLoopSource?

    init(onChange: @escaping @Sendable () -> Void) {
        self.onChange = onChange
    }

    deinit {
        if let runLoopSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .defaultMode) }
    }

    /// Call on the main thread.
    func start() {
        guard runLoopSource == nil else { return }
        // `@Sendable` is explicit because a C callback's closure otherwise infers MainActor isolation and traps when the system calls it off the main thread.
        let callback: IOPowerSourceCallbackType = { @Sendable context in
            guard let context else { return }
            Unmanaged<PowerSourceMonitor>.fromOpaque(context).takeUnretainedValue().onChange()
        }
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard let source = IOPSNotificationCreateRunLoopSource(callback, context)?.takeRetainedValue() else { return }
        runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
    }

    static func read() -> PowerSourceReading {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return .mains }

        let battery = sources.lazy
            .compactMap { IOPSGetPowerSourceDescription(info, $0)?.takeUnretainedValue() as? [String: Any] }
            .first { $0[kIOPSTypeKey] as? String == kIOPSInternalBatteryType }
        guard let battery else { return .mains }

        let current = battery[kIOPSCurrentCapacityKey] as? Int
        let maximum = battery[kIOPSMaxCapacityKey] as? Int
        let percent = current.flatMap { current in maximum.map { $0 > 0 ? current * 100 / $0 : current } }
        // A Mac on a UPS reports that as its provider; it is not running down, so it counts as plugged in.
        let providing = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String?
        return PowerSourceReading(
            supply: providing == kIOPSBatteryPowerValue ? .battery : .adapter,
            batteryPercent: percent,
            isCharging: battery[kIOPSIsChargingKey] as? Bool ?? false
        )
    }
}
