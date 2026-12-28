import CoreGraphics
import Foundation

/// What each screen says its top chrome is, for a notice laid over all of them (see ``TopNoticePlacement``). The screen that showed last is the one in front.
public struct TopChromeReports: Equatable, Sendable {
    private struct Report: Equatable, Sendable {
        let screen: UUID
        var frames: [CGRect]
        let isOverPicture: Bool
    }

    /// Back to front. Kept per screen because a pushed page shows before or after the page under it hides, and a page left alive under an overlay never hides at all.
    private var reports: [Report] = []

    public init() {}

    public var frames: [CGRect] { reports.last?.frames ?? [] }

    /// Whether the screen in front is the Mac's picture, where a notice is chrome among chrome.
    public var isOverPicture: Bool { reports.last?.isOverPicture ?? false }

    /// A screen already showing keeps its place.
    public mutating func show(_ screen: UUID, frames: [CGRect], isOverPicture: Bool) {
        guard !reports.contains(where: { $0.screen == screen }) else { return update(screen, frames: frames) }
        reports.append(Report(screen: screen, frames: frames, isOverPicture: isOverPicture))
    }

    /// Ignored from a screen that is not showing: a covered page still lays out, and its report would put it in front.
    public mutating func update(_ screen: UUID, frames: [CGRect]) {
        guard let index = reports.firstIndex(where: { $0.screen == screen }) else { return }
        reports[index].frames = frames
    }

    public mutating func hide(_ screen: UUID) {
        reports.removeAll { $0.screen == screen }
    }
}
