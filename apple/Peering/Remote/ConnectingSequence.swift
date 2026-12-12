import SwiftUI

/// A still preview while the session loads: the last picture this Mac sent, as a blurred backdrop and again as a
/// screen in the middle, softer. It is replaced by the live picture rather than animated into it.
struct ConnectingSequence: View {
    /// 0 reaching the Mac, 1 securing, 2 waiting for the picture, 3 the picture has arrived.
    let reached: Int
    let hostName: String?
    var lastPicture: CGImage?
    let finished: () -> Void

    @State private var isFinishing = false

    /// From the moment the session is up until the live picture takes over.
    static let longestFinish: TimeInterval = 0.15

    private var caption: String {
        if isFinishing { return String(localized: "Connected") }
        return reached == 0 ? String(localized: "Reaching your Mac") : String(localized: "Securing the connection")
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let lastPicture {
                Image(decorative: lastPicture, scale: 1)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: 40, opaque: true)
                    .overlay(Color.black.opacity(0.55))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                    .ignoresSafeArea()
                    .transition(.opacity)
            }
            VStack(spacing: 22) {
                if let lastPicture {
                    Image(decorative: lastPicture, scale: 1)
                        .resizable()
                        .scaledToFit()
                        .blur(radius: 8, opaque: true)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.14)))
                        .shadow(color: .black.opacity(0.5), radius: 24, y: 10)
                        .padding(.horizontal, 28)
                        .transition(.opacity)
                }
                VStack(spacing: 6) {
                    Text(hostName ?? String(localized: "Your Mac"))
                        .font(DisplayFont.display(22))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small).tint(.white.opacity(0.7))
                        Text(caption)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.white.opacity(0.7))
                            .contentTransition(.opacity)
                    }
                }
            }
        }
        .animation(.easeInOut(duration: 0.3), value: reached)
        .accessibilityElement(children: .combine)
        .task(id: reached) { await finishIfArrived() }
    }

    private func finishIfArrived() async {
        guard reached >= 3, !isFinishing else { return }
        isFinishing = true
        try? await Task.sleep(for: .seconds(Self.longestFinish))
        guard !Task.isCancelled else { return }
        finished()
    }
}
