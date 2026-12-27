import CoreGraphics
import Foundation
import RemoteCore

enum RemoteCommandWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case mouseMove, mouseDown, mouseUp, scroll, keyDown, keyUp, textInput, switchSpace, switchToSpace, joystickMove
        case setCaptureSource, launchApplication, setStreamQuality, setVideoEnabled, refreshSpacePreviews, requestKeyframe
        case setParityGroup, setAudioEnabled, refreshSourceThumbnails, watchSourceThumbnails, setPrivacyMode, lockScreen
        case requestClipboard, pushClipboard, pushClipboardImage, reportDeviceOrientation, addVirtualDisplay
        case removeVirtualDisplay, renameVirtualDisplay, performWindowAction, openNewWindow, quitApplication
        case raiseApplication, setHostSettings
    }

    static let all: [RemoteCommand] = [
        .mouseMove(to: NormalizedPoint(x: 0.25, y: 0.75)),
        .mouseDown(button: .left),
        .mouseUp(button: .right),
        .scroll(dx: 1, dy: -2),
        .keyDown(keyCode: 12, modifiers: [.command, .shift]),
        .keyUp(keyCode: 12, modifiers: [.command]),
        .textInput("a"),
        .switchSpace(direction: .right),
        .switchToSpace(display: 3, index: 2),
        .joystickMove(dx: 4, dy: 5),
        .setCaptureSource(.window(9)),
        .launchApplication(bundleIdentifier: "com.example.editor"),
        .setStreamQuality(fps: 30, bitrateKbps: 8000),
        .setVideoEnabled(false),
        .refreshSpacePreviews,
        .requestKeyframe,
        .setParityGroup(6),
        .setAudioEnabled(true),
        .refreshSourceThumbnails,
        .watchSourceThumbnails(true),
        .setPrivacyMode(enabled: true),
        .lockScreen,
        .requestClipboard,
        .pushClipboard(text: "copied"),
        .pushClipboardImage(png: Data([1, 2, 3])),
        .reportDeviceOrientation(isLandscape: true),
        .addVirtualDisplay(name: "Side", width: 1170, height: 2532, startLandscape: true),
        .removeVirtualDisplay(displayID: 7),
        .renameVirtualDisplay(displayID: 7, name: "Desk"),
        .performWindowAction(windowID: 11, action: .minimize),
        .openNewWindow(bundleIdentifier: "com.example.editor"),
        .quitApplication(bundleIdentifier: "com.example.editor"),
        .raiseApplication(bundleIdentifier: "com.example.editor", windowID: 11),
        .setHostSettings(HostSettings(captureFrameRate: 60, keepMacAwake: true)),
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: RemoteCommand) -> Name {
        switch value {
        case .mouseMove: .mouseMove
        case .mouseDown: .mouseDown
        case .mouseUp: .mouseUp
        case .scroll: .scroll
        case .keyDown: .keyDown
        case .keyUp: .keyUp
        case .textInput: .textInput
        case .switchSpace: .switchSpace
        case .switchToSpace: .switchToSpace
        case .joystickMove: .joystickMove
        case .setCaptureSource: .setCaptureSource
        case .launchApplication: .launchApplication
        case .setStreamQuality: .setStreamQuality
        case .setVideoEnabled: .setVideoEnabled
        case .refreshSpacePreviews: .refreshSpacePreviews
        case .requestKeyframe: .requestKeyframe
        case .setParityGroup: .setParityGroup
        case .setAudioEnabled: .setAudioEnabled
        case .refreshSourceThumbnails: .refreshSourceThumbnails
        case .watchSourceThumbnails: .watchSourceThumbnails
        case .setPrivacyMode: .setPrivacyMode
        case .lockScreen: .lockScreen
        case .requestClipboard: .requestClipboard
        case .pushClipboard: .pushClipboard
        case .pushClipboardImage: .pushClipboardImage
        case .reportDeviceOrientation: .reportDeviceOrientation
        case .addVirtualDisplay: .addVirtualDisplay
        case .removeVirtualDisplay: .removeVirtualDisplay
        case .renameVirtualDisplay: .renameVirtualDisplay
        case .performWindowAction: .performWindowAction
        case .openNewWindow: .openNewWindow
        case .quitApplication: .quitApplication
        case .raiseApplication: .raiseApplication
        case .setHostSettings: .setHostSettings
        }
    }

    static let golden: [Name: String] = [
        .mouseMove: #"{"mouseMove":{"to":{"x":0.25,"y":0.75}}}"#,
        .mouseDown: #"{"mouseDown":{"button":0}}"#,
        .mouseUp: #"{"mouseUp":{"button":1}}"#,
        .scroll: #"{"scroll":{"dx":1,"dy":-2}}"#,
        .keyDown: #"{"keyDown":{"keyCode":12,"modifiers":1179648}}"#,
        .keyUp: #"{"keyUp":{"keyCode":12,"modifiers":1048576}}"#,
        .textInput: #"{"textInput":{"_0":"a"}}"#,
        .switchSpace: #"{"switchSpace":{"direction":"right"}}"#,
        .switchToSpace: #"{"switchToSpace":{"display":3,"index":2}}"#,
        .joystickMove: #"{"joystickMove":{"dx":4,"dy":5}}"#,
        .setCaptureSource: #"{"setCaptureSource":{"_0":{"window":{"_0":9}}}}"#,
        .launchApplication: #"{"launchApplication":{"bundleIdentifier":"com.example.editor"}}"#,
        .setStreamQuality: #"{"setStreamQuality":{"bitrateKbps":8000,"fps":30}}"#,
        .setVideoEnabled: #"{"setVideoEnabled":{"_0":false}}"#,
        .refreshSpacePreviews: #"{"refreshSpacePreviews":{}}"#,
        .requestKeyframe: #"{"requestKeyframe":{}}"#,
        .setParityGroup: #"{"setParityGroup":{"_0":6}}"#,
        .setAudioEnabled: #"{"setAudioEnabled":{"_0":true}}"#,
        .refreshSourceThumbnails: #"{"refreshSourceThumbnails":{}}"#,
        .watchSourceThumbnails: #"{"watchSourceThumbnails":{"_0":true}}"#,
        .setPrivacyMode: #"{"setPrivacyMode":{"enabled":true}}"#,
        .lockScreen: #"{"lockScreen":{}}"#,
        .requestClipboard: #"{"requestClipboard":{}}"#,
        .pushClipboard: #"{"pushClipboard":{"text":"copied"}}"#,
        .pushClipboardImage: #"{"pushClipboardImage":{"png":"AQID"}}"#,
        .reportDeviceOrientation: #"{"reportDeviceOrientation":{"isLandscape":true}}"#,
        .addVirtualDisplay: #"{"addVirtualDisplay":{"height":2532,"name":"Side","startLandscape":true,"width":1170}}"#,
        .removeVirtualDisplay: #"{"removeVirtualDisplay":{"displayID":7}}"#,
        .renameVirtualDisplay: #"{"renameVirtualDisplay":{"displayID":7,"name":"Desk"}}"#,
        .performWindowAction: #"{"performWindowAction":{"action":"minimize","windowID":11}}"#,
        .openNewWindow: #"{"openNewWindow":{"bundleIdentifier":"com.example.editor"}}"#,
        .quitApplication: #"{"quitApplication":{"bundleIdentifier":"com.example.editor"}}"#,
        .raiseApplication: #"{"raiseApplication":{"bundleIdentifier":"com.example.editor","windowID":11}}"#,
        .setHostSettings: #"{"setHostSettings":{"_0":{"captureFrameRate":60,"keepMacAwake":true}}}"#,
    ]
}

enum CaptureSourceWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case display, application, window, mosaic
    }

    static let all: [CaptureSource] = [
        .display(1),
        .application(501),
        .window(9),
        .mosaic(MosaicLayout(canvas: CGSize(width: 1280, height: 720), tiles: [MosaicTile(source: .window(9), rect: NormalizedRect(x: 0, y: 0, width: 0.5, height: 1))], frameRate: 15)),
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: CaptureSource) -> Name {
        switch value {
        case .display: .display
        case .application: .application
        case .window: .window
        case .mosaic: .mosaic
        }
    }

    static let golden: [Name: String] = [
        .display: #"{"display":{"_0":1}}"#,
        .application: #"{"application":{"_0":501}}"#,
        .window: #"{"window":{"_0":9}}"#,
        .mosaic: #"{"mosaic":{"_0":{"canvas":[1280,720],"frameRate":15,"tiles":[{"rect":{"height":1,"width":0.5,"x":0,"y":0},"source":{"window":{"_0":9}}}]}}}"#,
    ]
}

enum PreviewProxyCommandWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case fetch, cancel
    }

    static let all: [PreviewProxyCommand] = [
        .fetch(PreviewProxyRequest(id: 4, port: 3000, method: "GET", target: "/index.html", headers: [PreviewHeader(name: "Accept", value: "text/html")], body: Data([1]))),
        .cancel(id: 4),
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: PreviewProxyCommand) -> Name {
        switch value {
        case .fetch: .fetch
        case .cancel: .cancel
        }
    }

    static let golden: [Name: String] = [
        .fetch: #"{"fetch":{"_0":{"body":"AQ==","headers":[{"name":"Accept","value":"text\/html"}],"id":4,"method":"GET","port":3000,"target":"\/index.html"}}}"#,
        .cancel: #"{"cancel":{"id":4}}"#,
    ]
}

enum PreviewProxyEventWireSamples: WireSampleSet {
    enum Name: CaseIterable, Sendable {
        case head, body, end, failure
    }

    static let all: [PreviewProxyEvent] = [
        .head(id: 4, status: 200, headers: [PreviewHeader(name: "Content-Type", value: "text/html")]),
        .body(id: 4, data: Data([60, 112, 62])),
        .end(id: 4, truncated: false),
        .failure(id: 4, reason: .notListening),
    ]

    /// No `default`: a case added to the wire does not compile here until it has a name, and then the samples fail their test until it has a sample and its bytes.
    static func name(of value: PreviewProxyEvent) -> Name {
        switch value {
        case .head: .head
        case .body: .body
        case .end: .end
        case .failure: .failure
        }
    }

    static let golden: [Name: String] = [
        .head: #"{"head":{"headers":[{"name":"Content-Type","value":"text\/html"}],"id":4,"status":200}}"#,
        .body: #"{"body":{"data":"PHA+","id":4}}"#,
        .end: #"{"end":{"id":4,"truncated":false}}"#,
        .failure: #"{"failure":{"id":4,"reason":"notListening"}}"#,
    ]
}
