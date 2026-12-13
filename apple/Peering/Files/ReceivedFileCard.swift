import PeeringKit
import RemoteCore
import SwiftUI

/// A file someone on the Mac sent, at the top of whatever screen is showing. Nothing is fetched until Save: an offer can be large and the phone on cellular.
struct ReceivedFileCard: View {
    @Environment(SessionModel.self) private var model
    let offer: FileOffer

    private let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)

    var body: some View {
        let stage = model.receivedFileStage
        VStack(alignment: .leading, spacing: 12) {
            header(stage)
            actions(stage)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ColorPalette.backdrop.opacity(0.97), in: shape)
        .overlay(shape.strokeBorder(.white.opacity(0.14)))
        .shadow(color: .black.opacity(0.5), radius: 20, y: 10)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("receivedFile.card")
        .sensoryFeedback(.success, trigger: offer.id)
    }

    private func header(_ stage: ReceivedFileStage) -> some View {
        HStack(spacing: 11) {
            Image(systemName: offer.isFolder ? "folder.fill" : "doc.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(ColorPalette.ink)
                .frame(width: 38, height: 38)
                .background(.white.opacity(0.1), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(ColorPalette.ink)
                    .lineLimit(1)
                Text(detail(stage))
                    .font(.system(size: 12.5))
                    .foregroundStyle(stageIsFailure(stage) ? ColorPalette.danger : .white.opacity(0.6))
                    .lineLimit(3)
                    .contentTransition(.opacity)
            }
            Spacer(minLength: 4)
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

    @ViewBuilder
    private func actions(_ stage: ReceivedFileStage) -> some View {
        HStack(spacing: 10) {
            switch stage {
            case .offered:
                pill("Not now", filled: false) { model.declineReceivedFile(offer) }
                pill("Save", filled: true) { model.saveReceivedFile(offer) }
            case .fetching:
                pill("Cancel", filled: false) { model.declineReceivedFile(offer) }
            case .failed:
                pill("Close", filled: false) { model.finishReceivedFile(offer) }
                pill("Try again", filled: true) { model.saveReceivedFile(offer) }
            case .saved:
                pill("Done", filled: false) { model.finishReceivedFile(offer) }
            }
        }
    }

    private func pill(_ label: LocalizedStringKey, filled: Bool, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Text(label)
                .font(.system(size: 14.5, weight: .semibold))
                .foregroundStyle(filled ? ColorPalette.onInk : .white)
                .frame(maxWidth: .infinity)
                .frame(height: 42)
                .background(Capsule().fill(filled ? ColorPalette.ink : .white.opacity(0.12)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

private struct ReceivesFilesFromMac: ViewModifier {
    @Environment(SessionModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let offer = model.receivedFiles.current {
                    ReceivedFileCard(offer: offer)
                        .padding(.horizontal, 12)
                        .padding(.top, 6)
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                        .id(offer.id)
                }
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
}
