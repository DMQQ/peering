#if DEBUG
import SwiftUI

#Preview("Backdrop and top glow") {
    ZStack {
        AppBackdrop()
        TopGlow()
    }
    .ignoresSafeArea()
}

#Preview("Icon tiles", traits: .sizeThatFitsLayout) {
    HStack(spacing: 16) {
        IconTile(symbol: "wifi")
        IconTile(symbol: "faceid", size: 30)
    }
    .padding()
    .background(ColorPalette.backdrop)
}

#Preview("Wordmark", traits: .sizeThatFitsLayout) {
    Wordmark(size: 28, tracking: -1)
        .padding()
        .background(ColorPalette.backdrop)
}

#Preview("Screen header with detail") {
    TabScreenHeader("Connect", detail: "Pick a Mac to open.")
        .padding()
        .background(ColorPalette.backdrop)
}

#Preview("Screen header, no detail") {
    TabScreenHeader("Settings")
        .padding()
        .background(ColorPalette.backdrop)
}

#Preview("Section label", traits: .sizeThatFitsLayout) {
    SectionLabel("Trusted Macs")
        .padding()
        .background(ColorPalette.backdrop)
}
#endif
