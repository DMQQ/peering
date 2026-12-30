import PeeringKit
import RemoteCore
import SwiftUI

extension TerminalHubScreen {
    /// Safari's bottom bar: a disconnect control on the left, the tab strip in the middle and the + on the right, in blue. Asking to disconnect widens the glass over the whole bar.
    var tabSwitcher: some View {
        HStack(spacing: 10) {
            if !stripIsExpanded { disconnectMorph.zIndex(1).transition(.scale.combined(with: .opacity)) }
            Spacer(minLength: 0)
            HubTabs(
                selection: $tab,
                paging: paging,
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

    private var disconnectMorph: some View {
        MorphingGlassCard(
            isOpen: $asksToDisconnect,
            anchor: .bottomLeading,
            cardRadius: 42,
            accessibilityLabel: String(localized: "Disconnect")
        ) {
            Image(systemName: "power")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
        } card: {
            disconnectCard
        }
    }

    /// The question, what it means, and the one red action. A tap outside, on the dimmed page, is the way out.
    private var disconnectCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Disconnect from \(model.shownHostName ?? String(localized: "this Mac"))?")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
            Text("The connection to it closes. The Mac itself is left alone, and the shells running on it keep running.")
                .font(.system(size: 14))
                .foregroundStyle(.white.opacity(0.6))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            disconnectAction
                .padding(.top, 22)
        }
        .padding(20)
        .frame(width: 290, alignment: .leading)
    }

    /// The system's own glass button where there is one, so the pill has the refraction of the one in Photos.
    @ViewBuilder
    private var disconnectAction: some View {
        let label = Text("Disconnect")
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(Color(red: 1, green: 0.45, blue: 0.43))
            .frame(maxWidth: .infinity)
        if #available(iOS 26.0, *) {
            // The glass style adds its own inset around the label, so the label is shorter than the fallback's pill.
            Button { model.disconnect() } label: { label.frame(height: 34) }
                .buttonStyle(.glass)
        } else {
            Button { model.disconnect() } label: { label.frame(height: 48).background(.white.opacity(0.12), in: Capsule()) }
                .buttonStyle(.plain)
        }
    }

    private var cardIsOpen: Bool { asksToDisconnect || guideIsOpen || pickerOpen }

    /// Dims the page behind an open card, under the bar so the card that grows out of it stays clear. A tap on it closes the card.
    var cardScrim: some View {
        Color.black.opacity(cardIsOpen ? 0.4 : 0)
            .ignoresSafeArea()
            .allowsHitTesting(cardIsOpen)
            .onTapGesture { closeCards() }
            .animation(.easeOut(duration: 0.25), value: cardIsOpen)
    }

    func closeCards() {
        withAnimation(MorphingGlassCard<EmptyView, EmptyView>.morph) {
            asksToDisconnect = false
            guideIsOpen = false
            pickerOpen = false
        }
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
                    .frame(width: 52, height: 52)
                    .glassSurface(in: Circle(), interactive: true, tint: ColorPalette.accent)
            }
            .accessibilityLabel(String(localized: "Add to this folder"))
            .accessibilityIdentifier("hub-add")
        } else if showsAddButton {
            addMorph
        } else {
            Color.clear.frame(width: 52, height: 52)
        }
    }

    /// The + of the Agents and Terminals pages. Only Agents has something to ask first, so only there does it open into a card.
    private var addMorph: some View {
        MorphingGlassCard(
            isOpen: Binding { pickerOpen } set: { $0 ? addTapped() : closeCards() },
            anchor: .bottomTrailing,
            cardRadius: 34,
            buttonTint: ColorPalette.accent,
            accessibilityLabel: tab == .terminals ? String(localized: "New terminal") : String(localized: "New chat")
        ) {
            addGlyph
        } card: {
            agentPicker
        }
        .opensOnHold(picking: SlidePick.agentPicker) {
            guard tab == .agents, !pickerOpen, model.availableAgents.count > 1 else { return false }
            addTapped()
            return true
        }
        // The identifier reaches everything inside, so the open card's rows are left without it.
        .accessibilityIdentifier(pickerOpen ? "" : "hub-add")
    }

    private var addGlyph: some View {
        Image(systemName: "plus")
            .font(.system(size: 20, weight: .semibold))
            .foregroundStyle(.white)
    }
}
