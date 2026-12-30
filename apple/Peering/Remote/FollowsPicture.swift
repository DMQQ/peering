import SwiftUI

/// Redraws its content as the picture moves, and nothing around it: the position is read inside this view's own body, so the screen it stands in is not rebuilt with every frame of a zoom.
struct FollowsPicture<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View { content() }
}
