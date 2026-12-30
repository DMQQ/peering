import ImageIO
import SwiftUI
import UIKit
import WidgetKit

// Draws every Home Screen widget from its real layout and sample data. Run by Tools/render-widgets.sh.

let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let wallpaperPaths = Array(CommandLine.arguments.dropFirst(2))

func wallpaper(_ index: Int, maxPixels: Int = WidgetWallpaper.maxPixels) -> CGImage? {
    guard index < wallpaperPaths.count,
          let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: wallpaperPaths[index]) as CFURL, nil)
    else { return nil }
    let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: maxPixels] as CFDictionary
    return CGImageSourceCreateThumbnailAtIndex(source, 0, options)
}

enum Size {
    static let small = CGSize(width: 158, height: 158)
    static let medium = CGSize(width: 338, height: 158)
    static let large = CGSize(width: 338, height: 354)
}

@MainActor func render(_ name: String, _ size: CGSize, background: some View, content: some View) {
    let widget = ZStack {
        background
        content.padding(16)
    }
    .frame(width: size.width, height: size.height)
    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    .environment(\.colorScheme, .dark)
    let renderer = ImageRenderer(content: widget.padding(12).background(Color(white: 0.32)))
    renderer.scale = 3
    guard let data = renderer.uiImage?.pngData() else {
        FileHandle.standardError.write(Data("could not draw \(name)\n".utf8))
        return
    }
    do { try data.write(to: output.appending(path: "\(name).png")) } catch {
        FileHandle.standardError.write(Data("could not write \(name): \(error)\n".utf8))
    }
}

let now = Date()

func macRow(_ name: String, _ status: MacWidgetStatus, _ picture: Int, small: Bool = false, frame: ComputerFrame? = nil) -> MacsEntry.Row {
    MacsEntry.Row(
        mac: SharedStore.KnownMac(id: name, name: name, lastConnected: now.addingTimeInterval(-3600), frame: frame),
        status: status,
        wallpaper: wallpaper(picture, maxPixels: small ? 200 : WidgetWallpaper.maxPixels)
    )
}

func chat(_ title: String, _ folder: String, _ state: AgentChatSnapshot.State, symbol: String, done: Int = 0, total: Int = 0, activity: String? = nil) -> AgentChatSnapshot {
    AgentChatSnapshot(
        id: title, hostID: "mac", title: title, symbol: symbol, folder: folder, state: state, activity: activity,
        planDone: done, planTotal: total, planStepNumber: total > 0 ? done + 1 : nil, planStep: total > 0 ? "Write the tests" : nil,
        updatedAt: now
    )
}

MainActor.assumeIsolated {
    var liveRow = macRow("Studio", .inUse, 0, frame: .macMini)
    liveRow.liveSince = now.addingTimeInterval(-754)
    liveRow.livePath = "LAN"
    let oneMac = MacsEntry(date: now, rows: [liveRow])
    let threeMacs = MacsEntry(date: now, rows: [
        macRow("MacBook Pro", .lastConnected(now.addingTimeInterval(-600)), 0),
        macRow("Studio", .connected, 1, small: true, frame: .iMac),
        macRow("Mac mini", .offline(now.addingTimeInterval(-7200)), 2, small: true, frame: .macMini),
    ])
    let noMacs = MacsEntry(date: now, rows: [])
    for (name, entry, family, size) in [
        ("macs-small", threeMacs, WidgetFamily.systemSmall, Size.small),
        ("macs-small-live", oneMac, .systemSmall, Size.small),
        ("macs-medium", threeMacs, .systemMedium, Size.medium),
        ("macs-medium-live", oneMac, .systemMedium, Size.medium),
        ("macs-large", threeMacs, .systemLarge, Size.large),
        ("macs-large-one", oneMac, .systemLarge, Size.large),
        ("macs-small-empty", noMacs, .systemSmall, Size.small),
    ] {
        render(name, size, background: MacsWidgetView.Background(entry: entry, family: family), content: MacsWidgetView(entry: entry, family: family))
    }

    let lockScreen = CGSize(width: 364, height: 160)
    let running = [
        SessionActivityState.Work(name: "Site redesign", symbol: "sparkles", state: .live, detail: "Editing Hero.swift"),
        SessionActivityState.Work(name: "Relay deploy", symbol: "terminal", state: .live, detail: nil),
    ]
    let end = ActivityCardAction(title: "End", url: URL(string: "peering://disconnect")!, isEnding: true)
    let restore = ActivityCardAction(title: "Restore", url: URL(string: "peering://connect")!, systemImage: "arrow.clockwise", isProminent: true)
    for (name, card) in [
        ("activity-session", SessionActivityCard(name: "Studio", status: "Connected via LAN", tone: .live, startedAt: now.addingTimeInterval(-754), action: end, wallpaper: wallpaper(0, maxPixels: 240), frame: .iMac)),
        ("activity-session-work", SessionActivityCard(name: "Mac Studio", status: "Connected via Relay", tone: .live, startedAt: now.addingTimeInterval(-7540), action: end, work: running, wallpaper: wallpaper(1, maxPixels: 240), frame: .windowsPC)),
        ("activity-session-dropped", SessionActivityCard(name: "Mac mini", status: "Connection dropped", tone: .lost, action: restore, wallpaper: wallpaper(2, maxPixels: 240), frame: .macMini)),
    ] {
        render(name, lockScreen, background: SessionActivityCard.Background(wallpaper: card.wallpaper), content: card)
    }

    let macs = [SharedStore.KnownMac(id: "studio", name: "Studio")]
    for (name, connected) in [("status-connected", Set(["studio"])), ("status-idle", Set<String>())] {
        let entry = MacStatusEntry(date: now, macs: macs, connected: connected, wallpaper: wallpaper(1, maxPixels: 400))
        render(name, Size.small, background: WidgetBackdrop(), content: MacStatusView(entry: entry, family: .systemSmall))
    }

    let chats = [
        chat("Fix the login race", "peering/apple", .needsYou, symbol: "questionmark.bubble"),
        chat("Widget redesign", "peering/apple", .working, symbol: "paintbrush", done: 3, total: 7),
        chat("Release notes", "site", .finished, symbol: "doc.text"),
    ]
    let agents = AgentsEntry(date: now, chats: chats, updatedAt: now, wallpaper: wallpaper(0, maxPixels: 400))
    let one = AgentsEntry(date: now, chats: [chat("Horizontal view video frame sizing", "peering/apple", .finished, symbol: "sparkles")], updatedAt: now, wallpaper: wallpaper(0, maxPixels: 400))
    let two = AgentsEntry(date: now, chats: Array(chats.prefix(2).reversed()), updatedAt: now, wallpaper: wallpaper(0, maxPixels: 400))
    render("agents-medium-two", Size.medium, background: WidgetBackdrop(), content: AgentsEntryView(entry: two, family: .systemMedium))
    render("agents-large-one", Size.large, background: WidgetBackdrop(), content: AgentsEntryView(entry: one, family: .systemLarge))
    let working = AgentsEntry(date: now, chats: [chats[1]], updatedAt: now)
    render("agents-small", Size.small, background: WidgetBackdrop(), content: AgentsEntryView(entry: agents, family: .systemSmall))
    render("agents-small-plan", Size.small, background: WidgetBackdrop(), content: AgentsEntryView(entry: working, family: .systemSmall))
    render("agents-medium", Size.medium, background: WidgetBackdrop(), content: AgentsEntryView(entry: agents, family: .systemMedium))
    render("agents-medium-one", Size.medium, background: WallpaperBackdrop(wallpaper: one.wallpaper, style: .ambient), content: AgentsEntryView(entry: one, family: .systemMedium))
    render("agents-large", Size.large, background: WidgetBackdrop(), content: AgentsEntryView(entry: agents, family: .systemLarge))

    let waiting = ApprovalsEntry(date: now, waiting: [chats[0], chat("Delete old builds?", "tools", .needsYou, symbol: "trash")])
    let none = ApprovalsEntry(date: now, waiting: [])
    render("approvals-small", Size.small, background: WidgetBackdrop(), content: ApprovalsView(entry: waiting, family: .systemSmall))
    render("approvals-medium", Size.medium, background: WidgetBackdrop(), content: ApprovalsView(entry: waiting, family: .systemMedium))
    render("approvals-large", Size.large, background: WidgetBackdrop(), content: ApprovalsView(entry: waiting, family: .systemLarge))
    render("approvals-small-none", Size.small, background: WidgetBackdrop(), content: ApprovalsView(entry: none, family: .systemSmall))

    let routines = RoutinesEntry(date: now, routines: [
        .init(id: "a", name: "Nightly tests", outcome: .succeeded, lastRunAt: now.addingTimeInterval(-3600), nextRunAt: now.addingTimeInterval(5 * 3600), isEnabled: true),
        .init(id: "b", name: "Dependency check", outcome: .running, lastRunAt: now, nextRunAt: nil, isEnabled: true),
        .init(id: "c", name: "Weekly report", outcome: .failed, lastRunAt: now.addingTimeInterval(-86400), nextRunAt: now.addingTimeInterval(3 * 86400), isEnabled: true),
    ])
    render("routines-medium", Size.medium, background: WidgetBackdrop(), content: RoutinesView(entry: routines, family: .systemMedium))
}
