import PeeringKit
import RemoteCore
import SwiftUI

extension TerminalHubScreen {
    /// Safari's bottom bar: a disconnect control on the left, the tab strip in the middle and the + on the right, in blue. Asking to disconnect widens the glass over the whole bar.
    var tabSwitcher: some View {
        HStack(spacing: 10) {
            if asksToDisconnect {
                disconnectConfirmation.transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .leading)))
            } else {
                if !stripIsExpanded { disconnectButton.transition(.scale.combined(with: .opacity)) }
                Spacer(minLength: 0)
                HubTabs(
                    selection: $tab,
                    progress: $pageProgress,
                    isExpanded: $stripIsExpanded,
                    terminalCount: shellCards.filter(\.isRunning).count,
                    agentCount: model.agentCards.filter(\.isLive).count,
                    agentsBusy: model.agentCards.contains { $0.state == .working }
                )
                Spacer(minLength: 0)
                if !stripIsExpanded { addButton.transition(.scale.combined(with: .opacity)) }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 6)
        .animation(HubTabs.settle, value: stripIsExpanded)
        .animation(HubTabs.settle, value: asksToDisconnect)
    }

    private var disconnectButton: some View {
        Button { asksToDisconnect = true } label: {
            Image(systemName: "power")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 52, height: 52)
                .glassSurface(in: Circle(), interactive: true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "Disconnect"))
    }

    /// The power button grown into a bar that says what it will do, with the red action and a way out.
    private var disconnectConfirmation: some View {
        HStack(spacing: 10) {
            Text("Disconnect from \(model.shownHostName ?? String(localized: "this Mac"))?")
                .font(.system(size: 14.5, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .padding(.leading, 6)
            Spacer(minLength: 0)
            Button(String(localized: "Cancel")) { asksToDisconnect = false }
                .font(.system(size: 14.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.75))
                .buttonStyle(.plain)
            Button { model.disconnect() } label: {
                Text("Disconnect")
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .frame(height: 40)
                    .background(Color(red: 0.86, green: 0.25, blue: 0.22), in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity)
        .frame(height: 52)
        .glassSurface(in: Capsule(), interactive: false)
    }

    @ViewBuilder
    private var addButton: some View {
        if tab == .files {
            Menu {
                Button("New Folder", systemImage: "folder.badge.plus") { filesCommand = .newFolder }
                Button("New File", systemImage: "doc.badge.plus") { filesCommand = .newFile }
                Divider()
                Button("Files", systemImage: "folder") { filesCommand = .uploadFiles }
                Button("Photos & Videos", systemImage: "photo.on.rectangle") { filesCommand = .uploadPhotos }
            } label: {
                addGlyph
            }
            .accessibilityLabel(String(localized: "Add to this folder"))
            .accessibilityIdentifier("hub-add")
        } else if showsAddButton {
            Button(action: addTapped) { addGlyph }
                .buttonStyle(.plain)
                .accessibilityLabel(tab == .terminals ? String(localized: "New terminal") : String(localized: "New chat"))
                .accessibilityIdentifier("hub-add")
        } else {
            Color.clear.frame(width: 52, height: 52)
        }
    }

    private var addGlyph: some View {
        Image(systemName: "plus")
            .font(.system(size: 20, weight: .semibold))
            .foregroundStyle(.white)
            .rotationEffect(.degrees(pickerOpen && tab == .agents ? 45 : 0))
            .animation(Self.pickerSpring, value: pickerOpen)
            .frame(width: 52, height: 52)
            .glassSurface(in: Circle(), interactive: true, tint: ColorPalette.accent)
    }
}
