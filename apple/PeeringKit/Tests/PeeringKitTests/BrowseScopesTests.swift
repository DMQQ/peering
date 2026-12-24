import Foundation
import Testing
@testable import PeeringKit

struct BrowseScopesTests {
    @Test func aScopePastTheLimitIsAdmittedAndThatClientsOldestIsDropped() {
        var scopes = BrowseScopes(limit: 4)
        let other = UUID()
        scopes.open(other, for: "ipad")
        let ids = (0..<5).map { _ in UUID() }
        for id in ids { scopes.open(id, for: "phone") }

        #expect(!scopes.allows(ids[0], for: "phone"))
        #expect(ids.dropFirst().allSatisfy { scopes.allows($0, for: "phone") })
        #expect(scopes.allows(other, for: "ipad"))
    }

    @Test func aScopeBelongsOnlyToWhoOpenedItAndGoesWithThem() {
        var scopes = BrowseScopes(limit: 4)
        let id = UUID()
        scopes.open(id, for: "phone")

        #expect(!scopes.allows(id, for: "ipad"))
        scopes.close(for: "phone")
        #expect(!scopes.allows(id, for: "phone"))
    }
}
