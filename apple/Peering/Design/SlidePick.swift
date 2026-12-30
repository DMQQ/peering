import Observation
import SwiftUI

/// Which row a sliding finger is over, so a menu can light it and take it on release.
@MainActor @Observable
final class SlidePick {
    struct Release: Equatable {
        let id: String
        let number: Int
    }

    /// Shared by the dock icon being held and the card it opens, which are far apart in the view tree.
    static let dockCard = SlidePick()
    /// The hub's + and the agents it opens into.
    static let agentPicker = SlidePick()

    private(set) var hovered: String?
    private(set) var released: Release?
    @ObservationIgnored private var frames: [String: CGRect] = [:]

    func offer(_ id: String, at frame: CGRect) { frames[id] = frame }

    func withdraw(_ id: String) { frames[id] = nil }

    func slide(to point: CGPoint) {
        let found = target(at: point)
        if found != hovered { hovered = found }
    }

    /// `origin` is the row the finger came down on: its own button answers for it.
    func release(startedAt origin: CGPoint? = nil) {
        defer { hovered = nil }
        guard let hovered, hovered != origin.flatMap(target(at:)) else { return }
        released = Release(id: hovered, number: (released?.number ?? 0) + 1)
    }

    /// The touch was taken away, so nothing is picked.
    func cancel() {
        if hovered != nil { hovered = nil }
    }

    private func target(at point: CGPoint) -> String? {
        frames.first { $0.value.contains(point) }?.key
    }

    /// For rows the finger came down among; the hold on a dock icon drives ``slide(to:)`` itself.
    var drag: some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .onChanged { self.slide(to: $0.location) }
            .onEnded { self.release(startedAt: $0.startLocation) }
    }
}

extension View {
    /// The row is lit while the finger is over it, and `pick` runs if the finger lifts there.
    func slideTarget(_ id: String, on board: SlidePick, pick: @escaping () -> Void) -> some View {
        modifier(SlideTarget(id: id, board: board, pick: pick))
    }
}

private struct SlideTarget: ViewModifier {
    let id: String
    let board: SlidePick
    let pick: () -> Void

    func body(content: Content) -> some View {
        content
            .rowHighlight(board.hovered == id)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { board.offer(id, at: $0) }
            .onDisappear { board.withdraw(id) }
            .onChange(of: board.released) { _, released in if released?.id == id { pick() } }
            .sensoryFeedback(.selection, trigger: board.hovered == id) { _, isOver in isOver }
    }
}

/// Lights a row under the finger that is on it.
struct RowPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.rowHighlight(configuration.isPressed)
    }
}

extension Animation {
    /// A press background comes up softly and leaves more slowly, so a quick tap is still seen.
    static func highlight(_ isOn: Bool) -> Animation { .easeOut(duration: isOn ? 0.18 : 0.35) }
}

private extension View {
    func rowHighlight(_ isOn: Bool) -> some View {
        background(ColorPalette.ink.opacity(isOn ? 0.12 : 0), in: Capsule())
            .animation(.highlight(isOn), value: isOn)
    }
}
