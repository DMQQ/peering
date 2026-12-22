import SwiftUI

/// A Mac desktop in shapes: wallpaper, two windows, a dock and the pointer. Drawn to any size from fractions of it.
struct DrawnDesktop: View {
    /// The pointer's tip, as fractions of the desktop.
    let pointer: CGPoint

    var body: some View {
        GeometryReader { screen in
            let width = screen.size.width
            let height = screen.size.height
            ZStack(alignment: .topLeading) {
                // Inside the frame is the one place entitled to colour.
                LinearGradient(
                    colors: [Color(red: 0.13, green: 0.18, blue: 0.42), Color(red: 0.55, green: 0.27, blue: 0.48), Color(red: 0.96, green: 0.55, blue: 0.36)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                window(lines: [0.8, 0.55, 0.7, 0.4], unit: width)
                    .frame(width: width * 0.56, height: height * 0.56)
                    .offset(x: width * 0.07, y: height * 0.13)
                window(lines: [0.6, 0.85, 0.5], unit: width)
                    .frame(width: width * 0.44, height: height * 0.46)
                    .offset(x: width * 0.49, y: height * 0.31)
                dock(unit: width)
                    .frame(width: width, height: height, alignment: .bottom)
                Image(systemName: "cursorarrow")
                    .font(.system(size: width * 0.07, weight: .bold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.6), radius: 1, y: 1)
                    .offset(x: width * pointer.x, y: height * pointer.y)
            }
        }
    }

    private func window(lines: [CGFloat], unit: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: unit * 0.025, style: .continuous)
        return GeometryReader { window in
            VStack(alignment: .leading, spacing: unit * 0.025) {
                HStack(spacing: unit * 0.012) {
                    ForEach([Color.red, .yellow, .green], id: \.self) { light in
                        Circle().fill(light).frame(width: unit * 0.018, height: unit * 0.018)
                    }
                }
                ForEach(Array(lines.enumerated()), id: \.offset) { _, share in
                    Capsule()
                        .fill(.white.opacity(0.22))
                        .frame(width: (window.size.width - unit * 0.06) * share, height: unit * 0.018)
                }
            }
            .padding(unit * 0.03)
            .frame(width: window.size.width, height: window.size.height, alignment: .topLeading)
            .background(Color(white: 0.11).opacity(0.94), in: shape)
        }
        .shadow(color: .black.opacity(0.35), radius: unit * 0.02, y: unit * 0.01)
    }

    private func dock(unit: CGFloat) -> some View {
        HStack(spacing: unit * 0.016) {
            ForEach([Color.blue, .green, .orange, .pink, .purple, .gray], id: \.self) { tile in
                RoundedRectangle(cornerRadius: unit * 0.012, style: .continuous)
                    .fill(tile.gradient)
                    .frame(width: unit * 0.05, height: unit * 0.05)
            }
        }
        .padding(unit * 0.012)
        .background(.white.opacity(0.22), in: RoundedRectangle(cornerRadius: unit * 0.022, style: .continuous))
        .padding(.bottom, unit * 0.015)
    }
}
