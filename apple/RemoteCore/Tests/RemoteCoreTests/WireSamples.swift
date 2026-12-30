import CoreGraphics
import Foundation
import RemoteCore

/// Every sample set, for a rule that holds for all of the wire.
enum WireSamples {
    static let sets: [any WireSampleSet.Type] = [
        RemoteCommandWireSamples.self, CaptureSourceWireSamples.self,
        PreviewProxyCommandWireSamples.self, PreviewProxyEventWireSamples.self,
        TerminalRequestWireSamples.self, TerminalEventWireSamples.self, RemoteFileOperationWireSamples.self,
        AgentRequestWireSamples.self, AgentApprovalDecisionWireSamples.self, AgentGitHubActionWireSamples.self,
        AgentRoutineScheduleWireSamples.self, AgentEventWireSamples.self, AgentStreamPayloadWireSamples.self,
        MouseButtonWireSamples.self, WindowActionWireSamples.self, SpaceDirectionWireSamples.self,
        RemoteEntryKindWireSamples.self, TerminalAttentionKindWireSamples.self, RemoteFileKindWireSamples.self,
        PreviewFailureWireSamples.self, CaptureSourceKindWireSamples.self, VideoTransportWireSamples.self,
        VideoCodecWireSamples.self, AudioCodecWireSamples.self, LiveActivityKindWireSamples.self,
        PushEnvironmentWireSamples.self, ClipboardKindWireSamples.self, AgentPermissionModeWireSamples.self,
        AgentSessionStateWireSamples.self, AgentPlanStepStatusWireSamples.self, AgentChangeKindWireSamples.self,
        AgentGitOperationWireSamples.self, AgentGitHubMergeMethodWireSamples.self, AgentRoutineOutcomeWireSamples.self,
    ]
}

/// One value of each payload that is a struct, every field set, with the bytes it has always encoded to.
enum WirePayloadSamples {
    typealias Payload = Codable & Equatable & Sendable

    private static let display = CaptureSourceDescriptor(
        kind: .display, title: "Built-in", subtitle: "Main", source: .display(1), pixelSize: CGSize(width: 100, height: 50),
        isManagedVirtualDisplay: true
    )
    private static let application = CaptureSourceDescriptor(
        kind: .application, title: "Editor", bundleIdentifier: "com.example.editor", iconPNGData: Data([1]),
        thumbnail: SourceThumbnail(width: 4, height: 2, jpegData: Data([2])), source: .application(501),
        pixelSize: CGSize(width: 80, height: 60)
    )
    private static let spaces = SpaceInfo(displays: [
        SpaceDisplay(displayID: 1, count: 2, current: 1, previews: [SpacePreview(index: 1, width: 4, height: 2, jpegData: Data([3]))]),
    ])

    static let all: [(name: String, value: any Payload)] = [
        ("clientHello", ClientHello(
            clientID: "phone-1", clientName: "iPhone", protocolVersion: 21, wantsPairing: false, resumeSource: .display(1),
            lostPairing: false, takesOver: true, clientPlatform: "ios", videoCodecs: ["hevc", "h264"], sessionRef: "ref",
            supportsDirectCandidates: true, supportsStreams: true, supportsFrontmostApp: true, readsAgentThinking: true,
            readsWallpaper: true, acceptsFileOffers: true, readsHostSettings: true
        )),
        ("serverHello", ServerHello(
            serverID: "mac-1", hostName: "Mac", protocolVersion: 21, alreadyPaired: true, macAddresses: ["aa:bb:cc:dd:ee:ff"],
            supportsVirtualDisplayManagement: true, pushesTerminalAlertsWhileConnected: true, agentChatAgents: ["claude"],
            hostPlatform: "macos", supportsDirectInput: true, supportsStreams: true, answersPathPings: true,
            acceptsClientCandidates: true, quitsApplications: true, raisesApplications: true, searchesFiles: true,
            acceptsHostSettings: true, hostAppVersion: "1.0", hostAppBuild: "202612150", hostSystemVersion: "26.0"
        )),
        ("clientHelloSkippingUnknown", ClientHello(
            clientID: "phone-1", clientName: "iPhone", protocolVersion: 21, wantsPairing: false, skipsUnknownMessages: true
        )),
        ("serverHelloSkippingUnknown", ServerHello(
            serverID: "mac-1", hostName: "Mac", protocolVersion: 21, alreadyPaired: true, skipsUnknownMessages: true
        )),
        ("serverHelloNamingItsModel", ServerHello(
            serverID: "mac-1", hostName: "Mac", protocolVersion: 21, alreadyPaired: true, hostModel: "iMac19,1"
        )),
        ("pairingCommit", PairingCommit(commitment: Data([1, 2]))),
        ("pairingReveal", PairingReveal(ephemeralPublicKey: Data([3, 4]), nonce: Data([5, 6]))),
        ("pairConfirm", PairConfirm(accepted: true, proof: Data([7]))),
        ("pairResult", PairResult(accepted: false, reason: "declined")),
        ("notice", NoticePayload(
            message: "Locked", symbol: "lock", lockedDisplayID: 3, code: "screen-locked", promptDisplayID: 4, promptText: "Password"
        )),
        ("clipboardText", ClipboardPayload.text("copied")),
        ("clipboardConcealed", ClipboardPayload.text("copied").markedConcealed()),
        ("clipboardImage", ClipboardPayload.image(Data([8, 9]))),
        ("ping", PingPayload(sequence: 42)),
        ("error", ErrorPayload(code: "session", message: "ended")),
        ("catalog", CaptureCatalog(
            displays: [display], applications: [application], windows: [],
            installedApplications: [InstalledApplicationDescriptor(bundleIdentifier: "com.example.editor", title: "Editor", iconPNGData: Data([1]))],
            spaceInfo: spaces, dockBundleIdentifiers: ["com.example.editor"], runningBundleIdentifiers: ["com.example.editor"]
        )),
        ("hostSettings", HostSettings(
            captureResolution: "native", captureFrameRate: 60, captureCodec: "hevc", screenScale: 2, screenScaleSteps: 4,
            keepMacAwake: true, keepAwakeOnBattery: false, keepAwakeScheduleEnabled: true, keepAwakeStartHour: 8,
            keepAwakeEndHour: 18, wakeScheduleHour: 7, keepRunningWithLidClosed: true, lidCloseRuleInstalled: false, sleepNow: false
        )),
        ("videoConfig", VideoStreamConfig(sourceID: "display:1", codec: .hevc, pixelWidth: 100, pixelHeight: 50, parameterSets: [Data([1]), Data([2])])),
        ("audioConfig", AudioStreamConfig(codec: .pcmFloat32, sampleRate: 48000, channelCount: 2)),
        ("videoTransport", VideoTransportRequest(transport: .control, reason: "no picture")),
        ("videoKey", VideoKeyGrant(secret: Data([1, 2, 3]))),
        ("textFocus", TextFocus(isEditable: true)),
        ("fieldState", FieldState(text: "hello", selectionLocation: 1, selectionLength: 2, caret: NormalizedPoint(x: 0.5, y: 0.25))),
        ("frontmostApp", FrontmostApp(name: "Editor", bundleIdentifier: "com.example.editor", windowTitle: "a.txt")),
        ("fileOffer", FileOffer(id: WireSampleValues.id, name: "a.txt", path: "/tmp/a.txt", byteCount: 2, isFolder: false)),
        ("clientState", ClientStatePayload(background: true)),
        ("activityToken", ActivityTokenPayload(activity: .agentChat, pushToken: "ab12", pushToStartToken: "cd34", environment: .sandbox)),
        ("directCommand", DirectCommand(sequence: 9, command: .mouseMove(to: NormalizedPoint(x: 0.5, y: 0.25)))),
        ("directCandidates", DirectCandidates(addresses: ["203.0.113.7:51515"])),
        ("pointer", NormalizedPoint(x: 0.5, y: 0.25)),
    ]

    static func problems() -> [String] {
        all.flatMap { sample -> [String] in
            guard let expected = golden[sample.name] else {
                return ["\(sample.name) has no golden bytes; it encodes as \(WireSampleValues.sortedJSON(sample.value) ?? "nothing")"]
            }
            return WireSampleValues.problems(with: sample.value, golden: expected).map { "\(sample.name) \($0)" }
        }
    }
}
