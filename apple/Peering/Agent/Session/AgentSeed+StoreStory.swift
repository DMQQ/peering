#if DEBUG
import Foundation
import PeeringKit
import RemoteCore
import UIKit

/// What the App Store story captures show: an everyday request to an agent and a home folder with things in it.
extension AgentSeed {
    /// `-Peering.seedStoreWords <file>` with `-Peering.seedStoreLanguage <code>`: the translations the pretend Mac's own content is captured in.
    private static let storeWords: [String: String] = {
        let defaults = UserDefaults.standard
        guard let path = defaults.string(forKey: "Peering.seedStoreWords"), let language = defaults.string(forKey: "Peering.seedStoreLanguage"),
              let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
              let words = try? JSONDecoder().decode([String: [String: String]].self, from: data) else { return [:] }
        return words[language] ?? [:]
    }()

    static func told(_ english: String) -> String { storeWords[english] ?? english }

    static var tripPhotos: [AgentStreamEvent.Payload] {
        [
            .userPrompt(text: told("What did I bring back from the coast?")),
            .turnStarted,
            .textFinal(text: told("214 photos and one film, 284 MB. Nothing is backed up yet.")),
            .turnFinished(summary: AgentTurnSummary(ok: true)),
            .userPrompt(text: told("Sort my trip photos by day and pick the ten best.")),
            .turnStarted,
            .toolStarted(call: AgentToolCall(id: "p1", name: "Read", title: told("Looked through 214 photos"), detail: "Pictures/\(told("Trip photos"))")),
            .toolFinished(callID: "p1", ok: true, output: nil, truncated: false),
            .textFinal(text: told("Three days, 214 photos. Each day now has its own folder, and the ten best are picked: four from the lake, six from the dunes.")),
            .toolStarted(call: AgentToolCall(id: "p2", name: "Write", title: told("Made an album"), detail: "Pictures/\(told("Trip photos"))/\(told("Best ten"))")),
            .toolFinished(callID: "p2", ok: true, output: nil, truncated: false),
            // The app words a known tool's activity in English only; one it does not know keeps the title it is given.
            .approvalRequested(
                approvalID: "a1",
                call: AgentToolCall(id: "p3", name: storeWords.isEmpty ? "Write" : "Copy", title: told("Copy the best ten"), detail: "Desktop/\(told("Best ten"))"),
                reason: told("Puts ten photos on your Desktop.")
            ),
        ]
    }

    /// `-Peering.seedStoreFiles 1`: the home folder the pretend Mac lists.
    static var storeFiles: [RemoteDirectoryEntry]? {
        guard UserDefaults.standard.bool(forKey: "Peering.seedStoreFiles") else { return nil }
        // The day the pretend Mac's menu bar shows, so every screen of the set agrees on the date.
        let today = Date(timeIntervalSince1970: 1_784_106_000)
        let folders = [("Desktop", 2.0), ("Documents", 9), (told("Trip photos"), 4)].map { name, days in
            RemoteDirectoryEntry(name: name, isDirectory: true, isSymlink: false, size: 0, permissions: "drwxr-xr-x", modified: today - days * 86_400)
        }
        let files: [(String, Int64, Double)] = [
            ("\(told("Lemon cake")).pages", 1_840_000, 3), ("\(told("Home budget")).numbers", 684_000, 5), ("Night Bus.mp3", 9_260_000, 11),
            ("\(told("Tickets")).pdf", 312_000, 16), ("\(told("Trip film")).mp4", 284_000_000, 8), ("\(told("Packing list")).txt", 2_100, 1),
            ("\(told("Flat plan")).pdf", 1_120_000, 2), ("\(told("Choir songs")).zip", 48_600_000, 21),
        ]
        return folders + files.map { name, size, days in
            RemoteDirectoryEntry(name: name, isDirectory: false, isSymlink: false, size: size, permissions: "-rw-r--r--", modified: today - days * 86_400)
        }
    }
}

extension MacSession {
    /// `-Peering.seedStoreMac <folder>`: wallpaper.jpg and one icon per app, as a real Mac sends them, with `-Peering.seedStoreApp <name>` on screen.
    func seedStoreMac() {
        let defaults = UserDefaults.standard
        guard let folder = defaults.string(forKey: "Peering.seedStoreMac"), let shown = defaults.string(forKey: "Peering.seedStoreApp") else { return }
        let file = { (name: String) in try? Data(contentsOf: URL(fileURLWithPath: folder).appending(path: name)) }
        let size = defaults.string(forKey: "Peering.seedPicture").flatMap(UIImage.init(contentsOfFile:))?.size ?? CGSize(width: 2880, height: 1800)
        let apps = ["Cutter", "Notes", "Music", "Sheets"].enumerated().map { index, name in
            CaptureSourceDescriptor(kind: .application, title: AgentSeed.told(name), bundleIdentifier: "store.\(name)", iconPNGData: file("icon-\(name).png"), source: .application(Int32(index + 1)), pixelSize: size)
        }
        catalog = CaptureCatalog(
            displays: [CaptureSourceDescriptor(kind: .display, title: "Studio Display", source: .display(1), pixelSize: size)],
            applications: apps,
            dockBundleIdentifiers: apps.compactMap(\.bundleIdentifier),
            runningBundleIdentifiers: apps.compactMap(\.bundleIdentifier)
        )
        activeSourceID = apps.first { $0.bundleIdentifier == "store.\(shown)" }?.id ?? CaptureSource.display(1).stableID
        picture = PictureIdentity(sourceID: activeSourceID, pixelSize: size, contentMovesOnItsOwn: false)
        hostID = "store-story"
        if let wallpaper = file("wallpaper.jpg") { WallpaperStore.save(wallpaper, hostID: "store-story") }
    }
}
#endif
