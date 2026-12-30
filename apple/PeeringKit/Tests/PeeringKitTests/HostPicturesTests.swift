import Foundation
import Testing

@testable import PeeringKit

@Suite struct HostPicturesTests {
    private let temporary = TemporaryDefaults()

    @Test func theModelAndThePickSurviveARelaunch() {
        let defaults = temporary.make()
        var pictures = HostPictures(defaults: defaults)
        pictures.remember(model: "Mac mini (M2, 2023)", forHost: "a")
        pictures.setPick("iMac", forHost: "a")

        let relaunched = HostPictures(defaults: defaults)
        #expect(relaunched.model(ofHost: "a") == "Mac mini (M2, 2023)")
        #expect(relaunched.pick(forHost: "a") == "iMac")
        #expect(relaunched.model(ofHost: "b") == nil)
        #expect(relaunched.pick(forHost: "b") == nil)
    }

    @Test func aHostThatStopsNamingItsModelKeepsTheLastOne() {
        var pictures = HostPictures(defaults: temporary.make())
        let isNews = ["iMac19,1", nil, "  ", "iMac19,1"].map { pictures.remember(model: $0, forHost: "a") }
        #expect(isNews == [true, false, false, false])
        #expect(pictures.model(ofHost: "a") == "iMac19,1")
    }

    @Test func goingBackToAutomaticKeepsTheModel() {
        let defaults = temporary.make()
        var pictures = HostPictures(defaults: defaults)
        pictures.remember(model: "iMac19,1", forHost: "a")
        pictures.setPick("macMini", forHost: "a")
        pictures.setPick(nil, forHost: "a")
        #expect(HostPictures(defaults: defaults).pick(forHost: "a") == nil)
        #expect(HostPictures(defaults: defaults).model(ofHost: "a") == "iMac19,1")
    }

    @Test func anEndlessModelIsCutShort() throws {
        var pictures = HostPictures(defaults: temporary.make())
        pictures.remember(model: String(repeating: "x", count: 5000), forHost: "a")
        #expect(try #require(pictures.model(ofHost: "a")).count == 80)
    }
}
