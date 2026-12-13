#if DEBUG
import PeeringKit
import SwiftUI

#Preview("Session surface, connected over LAN") {
    @Previewable @State var route: [RemoteRoute] = []
    SessionSurface(route: $route, openModePicker: {})
        .previewEnvironment(.connected(.lan))
}

#Preview("Session surface, connected over relay") {
    @Previewable @State var route: [RemoteRoute] = []
    SessionSurface(route: $route, openModePicker: {})
        .previewEnvironment(.connected(.relay))
}
#endif
