import PeeringKit
import RemoteCore
import SwiftUI

extension TerminalHubScreen {
    /// Safari's bottom bar: a disconnect control on the left, the tab strip in the middle and the + on the right, in blue. Asking to disconnect widens the glass over the whole bar.
    var tabSwitcher: some View {
        HStack(spacing: 10) {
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
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 6)
        .animation(HubTabs.settle, value: stripIsExpanded)
    }

    private var disconnectButton: some View {
        Button { withAnimation(Self.pickerSpring) { asksToDisconnect.toggle() } } label: {
            Image(systemName: "power")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 52, height: 52)
                .glassSurface(in: Circle(), interactive: true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "Disconnect"))
    }

    /// A square glass card that opens from the power button: what will happen, the red action, and a way out. Over a dimmed page, so a tap anywhere else is the way out too.
    var disconnectPopover: some View {
        ZStack(alignment: .bottomLeading) {
            if asksToDisconnect {
                Color.black.opacity(0.4)
                    .ignoresSafeArea()
                    .onTapGesture { withAnimation(Self.pickerSpring) { asksToDisconnect = false } }
                    .transition(.opacity)
                VStack(alignment: .leading, spacing: 14) {
                    Image(systemName: "power")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                    Text("Disconnect from \(model.shownHostName ?? String(localized: "this Mac"))?")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                    VStack(spacing: 8) {
                        Button { model.disconnect() } label: {
                            Text("Disconnect")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(Color(red: 0.86, green: 0.25, blue: 0.22), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        Button { withAnimation(Self.pickerSpring) { asksToDisconnect = false } } label: {
                            Text("Cancel")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(.white.opacity(0.75))
                                .frame(maxWidth: .infinity)
                                .frame(height: 36)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(18)
                .frame(width: 240, alignment: .leading)
                .glassSurface(in: RoundedRectangle(cornerRadius: 28, style: .continuous), interactive: false)
                .padding(.leading, 16)
                .padding(.bottom, 70)
                .transition(.scale(scale: 0.2, anchor: .bottomLeading).combined(with: .opacity))
            }
        }
        .allowsHitTesting(asksToDisconnect)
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
