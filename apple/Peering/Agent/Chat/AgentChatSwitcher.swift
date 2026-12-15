import PeeringKit
import RemoteCore
import SwiftUI

/// Every open chat as a card, the way a browser lays out its tabs. Opening shrinks the chat you were reading into its card, and choosing a card grows it back to fill the screen. A chat that needs an answer is outlined in the state blue.
struct AgentChatSwitcher: View {
    let cards: [AgentCardDigest]
    let current: UUID
    let select: (UUID) -> Void
    let rename: (UUID) -> Void
    let close: (UUID) -> Void
    let done: () -> Void

    @Namespace private var zoom
    /// The card filling the screen: the open chat's when this appears, shrunk into the grid at once, then whichever is chosen on its way out.
    @State private var expanded: UUID?

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    init(cards: [AgentCardDigest], current: UUID, select: @escaping (UUID) -> Void, rename: @escaping (UUID) -> Void, close: @escaping (UUID) -> Void, done: @escaping () -> Void) {
        self.cards = cards
        self.current = current
        self.select = select
        self.rename = rename
        self.close = close
        self.done = done
        _expanded = State(initialValue: current)
    }

    var body: some View {
        ZStack {
            ColorPalette.backdrop
                .ignoresSafeArea()
                .opacity(expanded == nil ? 1 : 0)
            VStack(spacing: 0) {
                header
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(cards) { card in
                            if expanded == card.id {
                                Color.clear.frame(height: Self.tileHeight)
                            } else {
                                tile(card)
                                    .matchedGeometryEffect(id: card.id, in: zoom)
                            }
                        }
                    }
                    .padding(16)
                }
            }
            .opacity(expanded == nil ? 1 : 0)
        }
        .overlay {
            if let id = expanded, let card = cards.first(where: { $0.id == id }) {
                tileBody(card, isExpanded: true)
                    .matchedGeometryEffect(id: id, in: zoom)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
        }
        .onAppear { withAnimation(Self.zoom) { expanded = nil } }
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack {
            Text("Chats")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(ColorPalette.ink)
            Spacer()
            Button { open(current) } label: {
                Text("Done")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .frame(height: 36)
                    .glassSurface(in: Capsule(), interactive: true, tint: ColorPalette.accent)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    /// The chosen card grows to fill the screen, and only then is the chat swapped in beneath it.
    private func open(_ id: UUID) {
        guard expanded == nil else { return }
        withAnimation(Self.zoom) { expanded = id }
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            if id == current { done() } else { select(id) }
        }
    }

    private static let tileHeight: CGFloat = 250
    /// The display's own corner radius, so a card grown to fill the screen is cut like the screen.
    private static let screenCorner: CGFloat = 48
    private static let zoom = Animation.spring(duration: 0.32, bounce: 0)

    private func tile(_ card: AgentCardDigest) -> some View {
        Button { open(card.id) } label: { tileBody(card, isExpanded: false) }
            .buttonStyle(RailButtonStyle(scale: 0.97))
            .overlay(alignment: .topTrailing) { closeButton(card) }
            .contextMenu {
                Button("Rename", systemImage: "character.cursor.ibeam") { rename(card.id) }
                    .menuInk()
                Button("Close", systemImage: "xmark", role: .destructive) { close(card.id) }
                    .menuDanger()
            }
    }

    private func tileBody(_ card: AgentCardDigest, isExpanded: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: isExpanded ? Self.screenCorner : 22, style: .continuous)
        let waits = card.state == .awaitingApproval
        let isCurrent = card.id == current
        let snapshot = ChatSnapshots.shared.image(for: card.id)
        return Group {
            if let snapshot {
                snapshotFace(snapshot, card, waits: waits, isExpanded: isExpanded)
            } else {
                textFace(card, waits: waits, isCurrent: isCurrent, isExpanded: isExpanded)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: isExpanded ? .infinity : Self.tileHeight)
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(
                waits || isCurrent ? AnyShapeStyle(ColorPalette.accent.opacity(waits ? 1 : 0.6)) : AnyShapeStyle(.white.opacity(0.14)),
                lineWidth: waits || isCurrent ? 1.5 : 1
            )
            .opacity(isExpanded ? 0 : 1)
        }
        .contentShape(shape)
    }

    /// The chat as it looked, width-fitted and top aligned the way a browser shows a page, under a title strip. Expanded it is the bare picture, so the end of the zoom is the chat.
    private func snapshotFace(_ image: UIImage, _ card: AgentCardDigest, waits: Bool, isExpanded: Bool) -> some View {
        Color.clear
            .overlay(alignment: .top) {
                Image(uiImage: image).resizable().scaledToFill()
            }
            .overlay(alignment: .top) {
                header(card)
                    .padding(10)
                    .frame(maxWidth: .infinity)
                    .background(LinearGradient(colors: [.black.opacity(0.85), .clear], startPoint: .top, endPoint: .bottom))
                    .opacity(isExpanded ? 0 : 1)
            }
            .overlay(alignment: .bottom) {
                footer(card, waits: waits)
                    .padding(10)
                    .background(LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .top, endPoint: .bottom))
                    .opacity(isExpanded ? 0 : 1)
            }
    }

    /// A chat not seen yet this session has no picture, so its card shows the last thing it said.
    private func textFace(_ card: AgentCardDigest, waits: Bool, isCurrent: Bool, isExpanded: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            header(card)
            page(card)
            footer(card, waits: waits)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            ZStack {
                isExpanded ? ColorPalette.backdrop : Color.black.opacity(0.35)
                LinearGradient(
                    colors: [ColorPalette.accent.opacity(waits ? 0.34 : isCurrent ? 0.2 : 0.07), .clear],
                    startPoint: .top, endPoint: .center
                )
            }
        }
    }

    private func header(_ card: AgentCardDigest) -> some View {
        HStack(spacing: 8) {
            AgentSessionStateMark(state: card.state)
                .frame(width: 26, height: 26)
                .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text(card.title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(ColorPalette.ink)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.trailing, 30)
    }

    /// A small snapshot of the page, as a browser tab shows: the last thing the chat said, set small and fading out at the bottom.
    private func page(_ card: AgentCardDigest) -> some View {
        Text(card.preview ?? card.activity ?? "")
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(.white.opacity(0.62))
            .lineSpacing(2)
            .lineLimit(7)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(8)
            .background(.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .mask(LinearGradient(stops: [.init(color: .black, location: 0.6), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
    }

    private func footer(_ card: AgentCardDigest, waits: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "folder.fill")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            Text((card.directory as NSString).lastPathComponent)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer(minLength: 0)
            if waits {
                Image(systemName: "hand.raised.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(ColorPalette.accent)
                    .accessibilityLabel(Text("Waiting on you"))
            } else if let plan = card.plan, plan.total > 0 {
                Text(verbatim: "\(plan.completed)/\(plan.total)")
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func closeButton(_ card: AgentCardDigest) -> some View {
        Button { close(card.id) } label: {
            Image(systemName: "xmark")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white.opacity(0.7))
                .frame(width: 22, height: 22)
                .background(.white.opacity(0.1), in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "Close \(card.title)"))
    }
}
