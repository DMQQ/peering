import SwiftUI

/// Every computer but the current MacBook, drawn from ``ComputerFrame/canvas``. One canvas and fills, no strokes: a stroked lid copied into a list row crashed incremental builds.
struct ComputerDrawing<Screen: View>: View {
    let frame: ComputerFrame
    let width: CGFloat
    /// Off while something else is drawn where the Mac mini's logo is.
    var showsLogo = true
    @ViewBuilder var screen: () -> Screen

    var body: some View {
        let unit = width / ComputerFrame.canvas.width
        let focus = frame.focus
        Canvas { context, _ in
            context.scaleBy(x: unit, y: unit)
            ComputerPainter(context: context).paint(frame)
        }
        .frame(width: width, height: ComputerFrame.canvas.height * unit)
        .overlay(alignment: .topLeading) {
            Group {
                if frame.hasScreen {
                    screen()
                        .frame(width: focus.width * unit, height: focus.height * unit)
                        .clipShape(RoundedRectangle(cornerRadius: 1.2 * unit, style: .continuous))
                } else {
                    lid(unit: unit)
                }
            }
            .offset(x: focus.minX * unit, y: focus.minY * unit)
        }
        .accessibilityHidden(true)
    }

    /// The Mac mini's logo, and the shade that lets what replaces it be read on bright metal.
    private func lid(unit: CGFloat) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 31 * unit, style: .continuous)
                .fill(.black.opacity(showsLogo ? 0 : 0.5))
            Image(systemName: "apple.logo")
                .resizable()
                .scaledToFit()
                .foregroundStyle(LinearGradient(colors: [Color(white: 0.17), Color(white: 0.05)], startPoint: .top, endPoint: .bottom))
                .frame(height: 52 * unit)
                .opacity(showsLogo ? 1 : 0)
        }
        .frame(width: frame.focus.width * unit, height: frame.focus.height * unit)
    }
}
