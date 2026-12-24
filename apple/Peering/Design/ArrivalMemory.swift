/// Cards that have already made their entrance on this launch: switching tabs rebuilds them, and replaying the stagger each time reads as lag.
@MainActor
enum ArrivalMemory {
    static var seen = Set<String>()
}
