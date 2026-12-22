/// Whether a pointer position reported by the Mac replaces this device's. It does only until this device first places the pointer: a report carries no sequence number, so after a network stall it can describe a position many moves old, and no time window tells that apart from a fresh one.
public enum HostPointerAdoption {
    public static func adopts(isTouched: Bool, hasPlacedPointer: Bool) -> Bool {
        !isTouched && !hasPlacedPointer
    }
}
