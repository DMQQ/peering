import Testing

@testable import PeeringKit

@Suite("Whether the connection a session is on has drawn a picture of its own")
struct ConnectionPictureTests {
    private let first = ObjectIdentifier(Int.self)
    private let second = ObjectIdentifier(String.self)

    @Test("a picture counted before this connection was ready is not this connection's")
    func picturesOfEarlierConnectionsDoNotCount() {
        var picture = ConnectionPicture()
        picture.update(connection: first, isReady: false, isDescribed: false, framesArrived: 7)
        picture.update(connection: first, isReady: true, isDescribed: false, framesArrived: 7)
        #expect(!picture.hasArrived)
        picture.update(connection: first, isReady: true, isDescribed: true, framesArrived: 8)
        #expect(picture.hasArrived)
    }

    @Test("a new connection starts with no picture, also when the session never left ready")
    func aNewConnectionStartsWithoutOne() {
        var picture = ConnectionPicture()
        picture.update(connection: first, isReady: true, isDescribed: false, framesArrived: 0)
        picture.update(connection: first, isReady: true, isDescribed: true, framesArrived: 1)
        #expect(picture.hasArrived)
        picture.update(connection: second, isReady: true, isDescribed: false, framesArrived: 1)
        #expect(!picture.hasArrived)
        picture.update(connection: second, isReady: true, isDescribed: true, framesArrived: 2)
        #expect(picture.hasArrived)
    }

    @Test("the pictures of the connection before do not make a described new one look drawn")
    func anEarlierConnectionsPicturesAreNotTheNextOnes() {
        var picture = ConnectionPicture()
        picture.update(connection: first, isReady: true, isDescribed: false, framesArrived: 0)
        picture.update(connection: first, isReady: true, isDescribed: true, framesArrived: 5)
        picture.update(connection: second, isReady: true, isDescribed: true, framesArrived: 5)
        #expect(!picture.hasArrived)
        picture.update(connection: second, isReady: true, isDescribed: true, framesArrived: 6)
        #expect(picture.hasArrived)
    }

    @Test("a connection that ends loses its picture, and one drawn late by it does not count for the next")
    func anEndedConnectionHasNone() {
        var picture = ConnectionPicture()
        picture.update(connection: first, isReady: true, isDescribed: false, framesArrived: 0)
        picture.update(connection: first, isReady: true, isDescribed: true, framesArrived: 1)
        picture.update(connection: first, isReady: false, isDescribed: true, framesArrived: 1)
        #expect(!picture.hasArrived)
        picture.update(connection: first, isReady: false, isDescribed: true, framesArrived: 2)
        picture.update(connection: second, isReady: true, isDescribed: false, framesArrived: 2)
        #expect(!picture.hasArrived)
    }

    @Test("first seen under way with its stream described, a connection is taken to have its picture")
    func aSessionAlreadyUnderWayHasItsPicture() {
        var picture = ConnectionPicture()
        picture.update(connection: first, isReady: true, isDescribed: true, framesArrived: 3)
        #expect(picture.hasArrived)
    }

    @Test("a new connection first seen with its stream described and a picture drawn since the last look has its picture")
    func aDialMissedWholeHasItsPicture() {
        var picture = ConnectionPicture()
        picture.update(connection: first, isReady: false, isDescribed: false, framesArrived: 4)
        picture.update(connection: second, isReady: true, isDescribed: true, framesArrived: 5)
        #expect(picture.hasArrived)
    }

    @Test("first seen ready with nothing described or nothing ever drawn, a connection has no picture yet")
    func aFreshConnectionSeenAtReadyHasNone() {
        var undescribed = ConnectionPicture()
        undescribed.update(connection: first, isReady: true, isDescribed: false, framesArrived: 3)
        #expect(!undescribed.hasArrived)
        var nothingDrawn = ConnectionPicture()
        nothingDrawn.update(connection: first, isReady: true, isDescribed: true, framesArrived: 0)
        #expect(!nothingDrawn.hasArrived)
    }
}
