import CoreGraphics
import Testing

@Suite struct ComputerFrameTests {
    @Test(arguments: [
        ("MacBook Pro (14-inch, 2023)", ComputerFrame.macBook),
        ("MacBook Pro (16-inch, 2021)", .macBook),
        ("MacBook Pro (14-inch, M5)", .macBook),
        ("MacBook Air (M2, 2022)", .macBook),
        ("MacBook Air (15-inch, M4, 2025)", .macBook),
        ("MacBook Air (M1, 2020)", .olderMacBook),
        ("MacBook Pro (13-inch, M2, 2022)", .olderMacBook),
        ("MacBook Pro (16-inch, 2019)", .olderMacBook),
        ("MacBook (Retina, 12-inch, 2017)", .olderMacBook),
        ("MacBookPro16,1", .olderMacBook),
        ("MacBookAir9,1", .olderMacBook),
        ("MacBook10,1", .olderMacBook),
        ("iMac (24-inch, M3, 2023)", .iMac),
        ("iMac19,1", .iMac),
        ("iMacPro1,1", .iMac),
        ("Mac mini (M2, 2023)", .macMini),
        ("Macmini8,1", .macMini),
        ("Mac Studio (2023)", .macMini),
        ("Mac Pro (2023)", .macMini),
        ("MacPro7,1", .macMini),
    ])
    func aMacIsDrawnAsTheModelItNames(model: String, expected: ComputerFrame) {
        #expect(ComputerFrame(model: model, isWindows: false) == expected)
    }

    /// An app from before the hello named a model, and a name nobody has seen yet.
    @Test(arguments: [nil, "", "Mac14,9", "VirtualMac2,1"])
    func aMacThatNamesNoKnownModelKeepsTheMacBook(model: String?) {
        #expect(ComputerFrame(model: model, isWindows: false) == .macBook)
    }

    @Test func aWindowsHostIsAPCWhateverItSaysItsModelIs() {
        #expect(ComputerFrame(model: nil, isWindows: true) == .windowsPC)
        #expect(ComputerFrame(model: "iMac19,1", isWindows: true) == .windowsPC)
    }
}
