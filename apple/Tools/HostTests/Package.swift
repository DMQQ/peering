// swift-tools-version: 6.1
import PackageDescription

// Tests for host rules that need the host's own types, so cannot move to PeeringKit.
//
// `Sources/HostSources` holds symlinks to files in `apple/PeeringHost`, not copies, for the reason
// `Tools/CaptureProbe` gives: a test of a private copy proves the copy. A file is linked only when a
// test needs it and it compiles without the rest of the app. One that drags in half of it is a sign
// the rule should be extracted into a small type first.
let package = Package(
    name: "HostTests",
    platforms: [.macOS(.v14)],
    dependencies: [.package(path: "../../RemoteCore")],
    targets: [
        .target(
            name: "HostSources",
            dependencies: [.product(name: "RemoteCore", package: "RemoteCore")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "HostTests",
            dependencies: ["HostSources", .product(name: "RemoteCore", package: "RemoteCore")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
    ]
)
