import PeeringKit
import SwiftUI

/// What was picked in search and is still on its way onto the screen.
struct OpeningNote: Identifiable {
    let id = UUID()
    let title: String
    let icon: Data?
    let waitsFor: SearchOpening
}

struct OpeningNoteView: View {
    let note: OpeningNote
    let done: () -> Void

    @Environment(SessionModel.self) private var model

    var body: some View {
        HStack(spacing: 10) {
            ApplicationIcon(data: note.icon, fallback: "app", size: 24, showsTile: false)
            Text("Opening \(note.title)")
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
            ProgressView()
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .glassSurface(in: Capsule())
        .accessibilityElement(children: .combine)
        .task(id: note.id) { await waitUntilOver() }
    }

    private func waitUntilOver() async {
        let began = ContinuousClock.now
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(100))
            var isLaunchPending = false
            if case .application(let bundle) = note.waitsFor { isLaunchPending = model.isLaunching(bundle) }
            let waited = began.duration(to: .now) / .seconds(1)
            if note.waitsFor.isOver(shownSourceID: model.picture?.sourceID, isLaunchPending: isLaunchPending, elapsed: waited) {
                done()
                return
            }
        }
    }
}
