import Foundation
import os

/// Pins that last as long as the store that holds them.
struct MemoryPinBacking: PinBacking {
    private let slots = OSAllocatedUnfairLock(initialState: [PinSlot: Data]())

    func read(_ slot: PinSlot) -> PinRead {
        slots.withLock { $0[slot] }.map(PinRead.value) ?? .absent
    }

    func write(_ data: Data, to slot: PinSlot) -> Bool {
        slots.withLock { $0[slot] = data }
        return true
    }

    func delete(_ slot: PinSlot) -> Bool {
        slots.withLock { $0[slot] = nil }
        return true
    }
}
