import SwiftUI

struct ProgressOverlay: View {
    let title: String
    let detail: String?

    var body: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            VStack(spacing: 12) {
                ProgressView()
                Text(title).font(.headline)
                if let detail {
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(24)
            .glassSurface(in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }
}

/// Over a picture that may be frozen on its last frame: the link has gone quiet, so what shows is not what the Mac shows. Takes every touch so nothing is typed or clicked into it, and goes the moment the Mac answers.
struct StaleLinkOverlay: View {
    var body: some View {
        ZStack {
            Color.black.opacity(0.28).ignoresSafeArea()
            HStack(spacing: 9) {
                ProgressView()
                    .controlSize(.small)
                    .tint(.white.opacity(0.85))
                Text("Reconnecting")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.92))
            }
            .padding(.leading, 14)
            .padding(.trailing, 18)
            .frame(height: 40)
            .glassSurface(in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.35), radius: 14, y: 4)
        }
        .contentShape(Rectangle())
    }
}

/// A quiet wait for the first picture: a spinner and the Mac's name on the black, with no card over it.
struct PicturePlaceholder: View {
    let hostName: String?

    var body: some View {
        VStack(spacing: 10) {
            ProgressView().tint(.white.opacity(0.6))
            if let hostName {
                Text(hostName)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.45))
            }
        }
    }
}
