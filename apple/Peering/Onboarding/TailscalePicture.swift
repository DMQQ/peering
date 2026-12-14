import SwiftUI

/// Drawn, not a screenshot: Tailscale is not part of this app, and a picture of its screen would date. Sized from the width so it holds at any phone size in the frame.
struct TailscalePicture: View {
    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width

            VStack(spacing: 0) {
                device(symbol: "iphone", name: String(localized: "Your iPhone"), width: width)
                link(width: width)
                device(symbol: "laptopcomputer", name: String(localized: "Your Mac"), width: width)
            }
            .padding(.horizontal, width * 0.09)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black)
        }
        .accessibilityHidden(true)
    }

    private func device(symbol: String, name: String, width: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: width * 0.06, style: .continuous)
        return HStack(spacing: width * 0.04) {
            Image(systemName: symbol)
                .font(.system(size: width * 0.085, weight: .regular))
                .frame(width: width * 0.15, height: width * 0.15)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: width * 0.035, style: .continuous))
            VStack(alignment: .leading, spacing: width * 0.006) {
                Text(name)
                    .font(.system(size: width * 0.052, weight: .semibold))
                Text("Signed in to Tailscale")
                    .font(.system(size: width * 0.04))
                    .foregroundStyle(.white.opacity(0.55))
            }
            Spacer(minLength: 0)
            Circle()
                .fill(ColorPalette.accent)
                .frame(width: width * 0.03, height: width * 0.03)
        }
        .foregroundStyle(.white)
        .padding(width * 0.04)
        .overlay(shape.strokeBorder(Color.white.opacity(0.16), lineWidth: 1))
    }

    private func link(width: CGFloat) -> some View {
        VStack(spacing: width * 0.02) {
            Capsule().fill(Color.white.opacity(0.2)).frame(width: 1.5, height: width * 0.08)
            Text("Free, with your own account")
                .font(.system(size: width * 0.04, weight: .medium))
                .foregroundStyle(.white.opacity(0.8))
                .padding(.horizontal, width * 0.04)
                .padding(.vertical, width * 0.018)
                .overlay(Capsule().strokeBorder(ColorPalette.accent.opacity(0.7), lineWidth: 1))
            Capsule().fill(Color.white.opacity(0.2)).frame(width: 1.5, height: width * 0.08)
        }
        .padding(.vertical, width * 0.02)
    }
}
