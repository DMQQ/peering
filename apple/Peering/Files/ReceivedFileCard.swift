import PeeringKit
import RemoteCore
import SwiftUI

/// A file someone on the Mac sent, as one row over whatever screen is showing. Nothing is fetched until Save: an offer can be large and the phone on cellular.
struct ReceivedFileCard: View {
    @Environment(SessionModel.self) private var model
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let offer: FileOffer

    private let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)

    /// At the accessibility sizes the words take the width the buttons had, and the buttons go under them.
    private var isStacked: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        let stage = model.receivedFileStage
        let layout = isStacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 8))
        layout {
            header(stage)
            actions(stage)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Opaque under its tone: it lies over a picture that can be anything. An offer waits on an answer, so its tone is the state blue.
        .background {
            shape.fill(ColorPalette.backdrop.opacity(0.97))
                .overlay(shape.fill(stage == .offered ? ColorPalette.accent.opacity(0.24) : ColorPalette.surface))
        }
        .shadow(color: .black.opacity(0.5), radius: 20, y: 10)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("receivedFile.card")
        .sensoryFeedback(.success, trigger: offer.id)
    }

    private func header(_ stage: ReceivedFileStage) -> some View {
        HStack(spacing: 10) {
            Image(systemName: offer.isFolder ? "folder.fill" : "doc.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(ColorPalette.ink)
                .frame(width: 34, height: 34)
                .background(ColorPalette.ink.opacity(0.12), in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .scaledFont(size: 14.5, weight: .semibold, relativeTo: .subheadline)
                    .foregroundStyle(ColorPalette.ink)
                    .lineLimit(2)
                Text(detail(stage))
                    .scaledFont(size: 12.5, relativeTo: .footnote)
                    .foregroundStyle(stageIsFailure(stage) ? ColorPalette.danger : ColorPalette.onGlassSecondary)
                    .lineLimit(3)
                    .contentTransition(.opacity)
            }
            Spacer(minLength: 0)
        }
    }

    private var title: String {
        let mac = model.hostName ?? String(localized: "Your Mac")
        return offer.isFolder
            ? String(localized: "\(mac) sent a folder")
            : String(localized: "\(mac) sent a file")
    }

    private func detail(_ stage: ReceivedFileStage) -> String {
        switch stage {
        case .offered:
            guard let bytes = offer.byteCount else {
                return String(localized: "\u{201C}\(offer.name)\u{201D}, zipped when you save it")
            }
            return "\u{201C}\(offer.name)\u{201D} · \(bytes.formatted(.byteCount(style: .file)))"
        case .fetching(let progress):
            return progress ?? String(localized: "Fetching \u{201C}\(offer.name)\u{201D}…")
        case .failed(let reason):
            return reason
        case .saved:
            return String(localized: "\u{201C}\(offer.name)\u{201D} is on this iPhone.")
        }
    }

    private func stageIsFailure(_ stage: ReceivedFileStage) -> Bool {
        if case .failed = stage { true } else { false }
    }

    private enum Answer { case main, quiet, aside }

    private func actions(_ stage: ReceivedFileStage) -> some View {
        HStack(spacing: 8) {
            switch stage {
            case .offered:
                pill("Not now", .aside) { model.declineReceivedFile(offer) }
                pill("Save", .main) { model.saveReceivedFile(offer) }
            case .fetching:
                pill("Cancel", .quiet) { model.declineReceivedFile(offer) }
            case .failed:
                pill("Close", .aside) { model.finishReceivedFile(offer) }
                pill("Try again", .main) { model.saveReceivedFile(offer) }
            case .saved:
                pill("Done", .quiet) { model.finishReceivedFile(offer) }
            }
        }
    }

    /// In the row, putting the offer aside is a cross: the words would take the room the file's name needs. Stacked, there is room for them.
    private func pill(_ label: LocalizedStringKey, _ answer: Answer, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Group {
                if answer == .aside, !isStacked {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .frame(width: 34, height: 34)
                } else {
                    Text(label)
                        .scaledFont(size: 14, weight: .semibold, relativeTo: .subheadline)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.horizontal, 16)
                        .frame(maxWidth: isStacked ? .infinity : nil, minHeight: isStacked ? 44 : 34)
                }
            }
            .foregroundStyle(answer == .main ? ColorPalette.onInk : ColorPalette.ink)
            .background(answer == .main ? ColorPalette.ink : ColorPalette.ink.opacity(0.12), in: Capsule())
            .fingerTarget()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// The session screen's chrome along the top, in screen coordinates, which a notice laid over every screen stays clear of. Empty when that screen is not the one showing.
@Observable @MainActor
final class TopChrome {
    var frames: [CGRect] = []
}

private struct ReportsTopChrome: ViewModifier {
    let frames: [CGRect]
    @Environment(TopChrome.self) private var topChrome: TopChrome?

    func body(content: Content) -> some View {
        content
            .onChange(of: frames, initial: true) { _, frames in report(frames) }
            // A page pushed over this one leaves it alive but covered, and coming back changes nothing `onChange` watches.
            .onAppear { report(frames) }
            .onDisappear { report([]) }
    }

    private func report(_ frames: [CGRect]) {
        guard let topChrome, topChrome.frames != frames else { return }
        topChrome.frames = frames
    }
}

private struct ReceivesFilesFromMac: ViewModifier {
    @Environment(SessionModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var topChrome = TopChrome()

    func body(content: Content) -> some View {
        content
            .environment(topChrome)
            .overlay(alignment: .topLeading) {
                GeometryReader { proxy in
                    let bounds = proxy.frame(in: .global)
                    let place = TopNoticePlacement.placement(in: bounds, clearOf: topChrome.frames, maximumWidth: ChromeMetrics.statusBarMaxWidth)
                    if let offer = model.receivedFiles.current {
                        ReceivedFileCard(offer: offer)
                            // Over the picture it is chrome and stops where the chrome does. Elsewhere it grows further, but it lies over a screen in use: at the largest size it took a third of it and cut "Not now" short.
                            .dynamicTypeSize(...(topChrome.frames.isEmpty ? DynamicTypeSize.accessibility2 : .largestOverPicture))
                            .frame(width: place.width)
                            .offset(x: place.minX - bounds.minX, y: place.top - bounds.minY)
                            .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                            .id(offer.id)
                    }
                }
                .animation(Motion.settle, value: topChrome.frames)
            }
            .animation(Motion.settle, value: model.receivedFiles.current?.id)
            // Presented once the file is on the phone; closing it ends this offer and shows the next.
            .sheet(item: Binding(
                get: { model.receivedFileToShare.map(SharedFile.init) },
                set: { if $0 == nil, let offer = model.receivedFiles.current { model.finishReceivedFile(offer) } }
            )) { file in
                ActivityView(url: file.url)
                    .presentationDetents([.medium, .large])
            }
    }
}

private struct SharedFile: Identifiable {
    let url: URL
    var id: URL { url }
}

extension View {
    /// Shows what the Mac sends, from any screen. Applied once, at the root.
    func receivesFilesFromMac() -> some View {
        modifier(ReceivesFilesFromMac())
    }

    /// Says where this screen's top chrome is, and that it has gone when this view has.
    func reportsTopChrome(_ frames: [CGRect]) -> some View {
        modifier(ReportsTopChrome(frames: frames))
    }
}
