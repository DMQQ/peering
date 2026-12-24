import SwiftUI

struct ActivityBadge: View {
    let symbol: String
    let hue: Color
    var size: CGFloat = 34

    static func corner(_ size: CGFloat) -> CGFloat { size * 0.3 }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Self.corner(size), style: .continuous)
        let artwork = AgentArtwork.asset(for: symbol)
        // Claude's is a whole icon with its own background; the others are glyphs for the agent's colour.
        if artwork == "AgentClaude" {
            Image("AgentClaude")
                .resizable()
                .frame(width: size, height: size)
                .clipShape(shape)
        } else {
            Group {
                if let artwork {
                    Image(artwork).resizable().scaledToFit().frame(width: size * 0.6, height: size * 0.6)
                } else {
                    Image(systemName: symbol).font(.system(size: size * 0.45, weight: .bold))
                }
            }
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(hue, in: shape)
        }
    }
}
