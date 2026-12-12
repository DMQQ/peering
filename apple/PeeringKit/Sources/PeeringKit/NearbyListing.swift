/// What the Connect tab's Nearby list shows. A paired Mac is listed under Trusted Macs, which says when it is nearby:
/// listed in both, it appeared above that row each time a session ended and the search restarted, pushing it down.
public enum NearbyListing {
    public static func listed<ID: Hashable>(found: [ID], paired: Set<ID>) -> [ID] {
        found.filter { !paired.contains($0) }
    }

    /// "1 Mac found" over an empty list reads as a fault when every Mac found is a paired one listed below.
    public static func showsSearchStatus(foundCount: Int, listedCount: Int) -> Bool {
        foundCount == 0 || listedCount > 0
    }
}
