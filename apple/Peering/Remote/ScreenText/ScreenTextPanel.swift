import PeeringKit
import SwiftUI
import UIKit

/// The clipboard panel's "On screen" page: the shown frame is read on the phone and what is worth copying becomes a chip. A tap copies to the iPhone; links and addresses can also be opened here.
struct ScreenTextPanel: View {
    var onBack: () -> Void
    @Environment(SessionModel.self) private var model
    @State private var phase = Phase.reading
    @State private var items: [ScreenTextItem] = []
    @State private var isAskingModel = false
    @State private var justCopied: String?

    private enum Phase { case reading, done, noPicture }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            switch phase {
            case .reading:
                note(String(localized: "Reading the screen…"), spinning: true)
            case .noPicture:
                note(String(localized: "There is no picture to read yet."), spinning: false)
            case .done where items.isEmpty && !isAskingModel:
                note(String(localized: "Nothing to copy was found on this screen."), spinning: false)
            case .done:
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(items) { ScreenTextChip(item: $0, isCopied: justCopied == $0.id, copy: copy) }
                        if isAskingModel { note(String(localized: "Looking for more…"), spinning: true) }
                    }
                }
                .scrollIndicators(.hidden)
                .frame(maxHeight: 340)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .task { await read() }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Button(action: onBack) {
                HStack(spacing: 5) {
                    Image(systemName: "chevron.left").font(.system(size: 13, weight: .semibold))
                    Text("On screen").font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(ColorPalette.ink)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(RailButtonStyle(scale: 0.96))
            Spacer()
            Button(String(localized: "Read again")) { Task { await read() } }
                .font(.caption.weight(.semibold))
                .disabled(phase == .reading)
        }
    }

    private func note(_ text: String, spinning: Bool) -> some View {
        HStack(spacing: 8) {
            if spinning { ProgressView().controlSize(.small) }
            Text(text).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
    }

    private func read() async {
        guard let image = model.renderer.displayedPicture() else {
            phase = .noPicture
            return
        }
        withAnimation(Motion.settle) { phase = .reading }
        let reading = await ScreenTextReader.read(image)
        withAnimation(Motion.settle) {
            items = reading.items
            phase = .done
            isAskingModel = OnDeviceModel.isAvailable
        }
        guard OnDeviceModel.isAvailable else { return }
        let extra = await ScreenTextReader.modelItems(for: reading)
        withAnimation(Motion.settle) {
            items += extra
            isAskingModel = false
        }
    }

    private func copy(_ item: ScreenTextItem) {
        UIPasteboard.general.string = item.value
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        withAnimation(Motion.tap) { justCopied = item.id }
    }
}

#if DEBUG
#Preview("No picture yet") {
    ScreenTextPanel(onBack: {})
        .padding()
        .background(ColorPalette.backdrop)
        .previewEnvironment(.connected(.lan))
}
#endif
