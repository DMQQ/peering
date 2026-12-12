import Foundation
import RemoteCore
import Testing

struct WallpaperWireTests {
    @Test func helloFromAnOlderClientReadsAsNotReadingTheWallpaper() throws {
        let json = #"{"clientID":"a","clientName":"Phone","protocolVersion":1,"wantsPairing":false}"#
        let hello = try MessageCodec.decode(ClientHello.self, from: Data(json.utf8))
        #expect(hello.readsWallpaper == nil)
    }

    @Test func aClientThatReadsTheWallpaperSaysSo() throws {
        let hello = ClientHello(clientID: "a", clientName: "Phone", protocolVersion: 1, wantsPairing: false, readsWallpaper: true)
        let decoded = try MessageCodec.decode(ClientHello.self, from: MessageCodec.encode(hello))
        #expect(decoded.readsWallpaper == true)
    }

    @Test func theWallpaperTravelsWithFilesSoItCannotHoldUpInput() {
        #expect(StreamRouting.stream(for: Frame(kind: .wallpaper, payload: Data([0xFF, 0xD8]))) == .files)
    }

    @Test func wallpaperKindByteIsStable() {
        #expect(MessageKind.wallpaper.rawValue == 0x2D)
    }
}
