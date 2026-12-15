import PeeringKit
import RemoteCore
import SwiftUI

/// Every open chat as a card, the way a browser lays out its tabs. Opening shrinks the chat you were reading into its card, and choosing a card grows it back to fill the screen. Cards can be dragged into a new order. A chat that needs an answer is outlined in the state blue.
struct AgentChatSwitcher: View {
    struct Entry: Identifiable {
        let card: AgentCardDigest
        let session: RemoteAgentSession
        var id: UUID { card.id }
    }

    let entries: [Entry]
    let current: UUID
    /// The chat as it stood on screen, so the open chat shrinks from exactly what was there, bars and all.
    let openingPicture: UIImage?
    let select: (UUID) -> Void
    let rename: (UUID) -> Void
    let close: (UUID) -> Void
    let move: ([UUID]) -> Void
    let done: () -> Void

    @Namespace private var zoom
    /// The card filling the screen: the open chat's when this appears, shrunk into the grid at once, then whichever is chosen on its way out.
    @State private var expanded: UUID?
    @State private var dropTarget: UUID?
    @State private var order: [UUID]
    /// Held until the shrink has landed, then dissolved into the live miniature.
    @State private var showsPicture: Bool

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
    private static let tileHeight: CGFloat = 250
    /// The display's own corner radius, so a card grown to fill the screen is cut like the screen.
    private static let screenCorner: CGFloat = 48
    private static let zoom = Animation.spring(duration: 0.32, bounce: 0)

    init(entries: [Entry], current: UUID, openingPicture: UIImage?, select: @escaping (UUID) -> Void, rename: @escaping (UUID) -> Void, close: @escaping (UUID) -> Void, move: @escaping ([UUID]) -> Void, done: @escaping () -> Void) {
        self.entries = entries
        self.current = current
        self.openingPicture = openingPicture
        self.select = select
        self.rename = rename
        self.close = close
        self.move = move
        self.done = done
        _expanded = State(initialValue: current)
        _order = State(initialValue: entries.map(\.id))
        _showsPicture = State(initialValue: openingPicture != nil)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(ordered) { entry in
                        if expanded == entry.id {
                            Color.clear.frame(height: Self.tileHeight)
                        } else {
                            tile(entry)
                                .matchedGeometryEffect(id: entry.id, in: zoom)
                        }
                    }
                }
                .padding(16)
            }
            .background(ColorPalette.backdrop)
            .navigationTitle("Chats")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { open(current) } }
            }
        }
        .overlay {
            if let id = expanded, let entry = entries.first(where: { $0.id == id }) {
                face(entry, full: true)
                    .clipShape(RoundedRectangle(cornerRadius: Self.screenCorner, style: .continuous))
                    .matchedGeometryEffect(id: id, in: zoom)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
        }
        .onAppear {
            withAnimation(Self.zoom) { expanded = nil }
            Task {
                try? await Task.sleep(for: .milliseconds(380))
                withAnimation(.easeOut(duration: 0.25)) { showsPicture = false }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var ordered: [Entry] {
        let byID = Dictionary(entries.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return order.compactMap { byID[$0] }
    }

    /// A card's face: the live miniature, except for the chat that was open a moment ago, which keeps the picture of the screen it was.
    @ViewBuilder
    private func face(_ entry: Entry, full: Bool) -> some View {
        if entry.id == current, showsPicture, let picture = openingPicture {
            Color.clear
                .overlay(alignment: .top) { Image(uiImage: picture).resizable().scaledToFill() }
                .clipped()
        } else if full {
            AgentChatMiniature(session: entry.session, topInset: Self.barsAbove, bottomInset: Self.barsBelow)
        } else {
            AgentChatMiniature(session: entry.session)
        }
    }

    /// Where the real chat keeps its transcript: below the status bar and header, above the composer.
    private static var barsAbove: CGFloat { (UIApplication.shared.keyWindowSafeArea?.top ?? 59) + 44 }
    private static var barsBelow: CGFloat { (UIApplication.shared.keyWindowSafeArea?.bottom ?? 34) + 80 }

    /// The chosen card grows to fill the screen, and only then is the chat swapped in beneath it.
    private func open(_ id: UUID) {
        guard expanded == nil else { return }
        withAnimation(Self.zoom) { expanded = id }
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            if id == current { done() } else { select(id) }
        }
    }

    private func tile(_ entry: Entry) -> some View {
        let card = entry.card
        let waits = card.state == .awaitingApproval
        let isCurrent = card.id == current
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return Button { open(card.id) } label: {
            face(entry, full: false)
                .frame(maxWidth: .infinity)
                .frame(height: Self.tileHeight)
                .overlay(alignment: .bottom) { footer(card, waits: waits) }
                .clipShape(shape)
                .overlay {
                    shape.strokeBorder(
                        waits || isCurrent ? AnyShapeStyle(ColorPalette.accent.opacity(waits ? 1 : 0.6)) : AnyShapeStyle(.white.opacity(0.14)),
                        lineWidth: waits || isCurrent ? 1.5 : 1
                    )
                }
                .overlay { if dropTarget == card.id { shape.fill(.white.opacity(0.08)) } }
                .contentShape(shape)
        }
        .buttonStyle(RailButtonStyle(scale: 0.97))
        .overlay(alignment: .topTrailing) { closeButton(card) }
        .draggable(card.id.uuidString) {
            AgentChatMiniature(session: entry.session)
                .frame(width: 150, height: 200)
                .clipShape(shape)
        }
        .dropDestination(for: String.self) { items, _ in
            guard let moved = items.first.flatMap(UUID.init(uuidString:)) else { return false }
            withAnimation(Self.zoom) { order = AgentTabOrder.moving(moved, onto: card.id, in: order) }
            move(order)
            return true
        } isTargeted: { dropTarget = $0 ? card.id : nil }
        .contextMenu {
            Button("Rename", systemImage: "character.cursor.ibeam") { rename(card.id) }
                .menuInk()
            Button("Close", systemImage: "xmark", role: .destructive) { close(card.id) }
                .menuDanger()
        }
    }

    private func footer(_ card: AgentCardDigest, waits: Bool) -> some View {
        HStack(spacing: 6) {
            AgentSessionStateMark(state: card.state)
                .frame(width: 18, height: 18)
            Text(card.title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(ColorPalette.ink)
                .lineLimit(1)
            Spacer(minLength: 0)
            if waits {
                Image(systemName: "hand.raised.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(ColorPalette.accent)
                    .accessibilityLabel(Text("Waiting on you"))
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 22)
        .padding(.bottom, 9)
        .background(LinearGradient(colors: [.clear, .black.opacity(0.9)], startPoint: .top, endPoint: .bottom))
    }

    private func closeButton(_ card: AgentCardDigest) -> some View {
        Button { close(card.id) } label: {
            Image(systemName: "xmark")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.white.opacity(0.7))
                .frame(width: 22, height: 22)
                .background(.black.opacity(0.45), in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "Close \(card.title)"))
    }
}

private extension UIApplication {
    var keyWindowSafeArea: UIEdgeInsets? {
        connectedScenes.compactMap { $0 as? UIWindowScene }.first(where: { $0.activationState == .foregroundActive })?.keyWindow?.safeAreaInsets
    }
}
