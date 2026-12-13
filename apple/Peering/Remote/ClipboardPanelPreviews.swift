#if DEBUG
import PeeringKit
import SwiftUI

#Preview("Clipboard, connected") {
    @Previewable @State var chromeFrames: [ChromeRegion: CGRect] = [:]
    ClipboardPanel(chromeFrames: $chromeFrames)
        .previewEnvironment(.connected(.lan))
}

#Preview("Clipboard, connecting over relay") {
    @Previewable @State var chromeFrames: [ChromeRegion: CGRect] = [:]
    ClipboardPanel(chromeFrames: $chromeFrames)
        .previewEnvironment(.connecting(.relay))
}
#endif
