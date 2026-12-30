import PeeringKit
import SwiftUI

/// Which computer a paired host is drawn as: the one it says it is, or one picked here.
struct ComputerPictureSheet: View {
    let hostID: String

    @Environment(SessionModel.self) private var model

    private static let tileShape = RoundedRectangle(cornerRadius: 18, style: .continuous)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(String(localized: "computerPicture.title", defaultValue: "Picture"))
                    .font(.title3.weight(.semibold))
                    .padding(.leading, 4)
                    .padding(.trailing, 44)
                    .accessibilityAddTraits(.isHeader)
                automaticCard
                tiles
            }
            .padding(.horizontal, 16)
            .padding(.top, 24)
            .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .overlay(alignment: .topTrailing) { SheetCloseButton() }
        .presentationDetents([.height(570), .large])
        .presentationDragIndicator(.hidden)
        .preferredColorScheme(.dark)
    }

    private var automaticCard: some View {
        let isAutomatic = Binding {
            model.pickedComputerFrame(ofHost: hostID) == nil
        } set: { isOn in
            model.setComputerFrame(isOn ? nil : model.automaticComputerFrame(ofHost: hostID), forHost: hostID)
        }
        return Toggle(isOn: isAutomatic) {
            VStack(alignment: .leading, spacing: 2) {
                Text(String(localized: "Automatic")).font(.body.weight(.semibold))
                Text(automaticDetail).font(.footnote).foregroundStyle(ColorPalette.onGlassSecondary)
            }
            .foregroundStyle(ColorPalette.ink)
        }
        .tint(ColorPalette.accent)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .glassSurface(in: Self.tileShape, tint: .clear)
    }

    private var automaticDetail: String {
        let platform = HostPlatformMemory().platform(forHostID: hostID)
        guard platform == .windows || model.hostPictures.model(ofHost: hostID) != nil else {
            return String(localized: "A MacBook until this Mac reports its model")
        }
        return platform.adapt(String(localized: "Uses the model this Mac reports: \(model.automaticComputerFrame(ofHost: hostID).name)"))
    }

    private var tiles: some View {
        Grid(horizontalSpacing: 10, verticalSpacing: 10) {
            GridRow {
                tile(.macBook)
                tile(.olderMacBook)
            }
            GridRow {
                tile(.iMac)
                tile(.macMini)
            }
            GridRow { tile(.windowsPC).gridCellColumns(2) }
        }
    }

    private func tile(_ frame: ComputerFrame) -> some View {
        let isSelected = model.computerFrame(ofHost: hostID) == frame
        return Button {
            model.setComputerFrame(frame, forHost: hostID)
        } label: {
            VStack(spacing: 8) {
                MacThumbnail(hostID: hostID, status: .online, frame: frame, displayWidth: 100, showsDot: false)
                Text(frame.name)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(ColorPalette.ink)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .glassSurface(in: Self.tileShape, interactive: true, tint: isSelected ? ColorPalette.accent.opacity(0.55) : .clear)
            .contentShape(Self.tileShape)
        }
        .buttonStyle(RailButtonStyle(scale: 0.97))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#if DEBUG
#Preview("Picture") {
    ComputerPictureSheet(hostID: PreviewMacs.studio.id)
        .environment(SessionModel())
        .background(ColorPalette.backdrop)
}
#endif
