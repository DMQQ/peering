import SwiftUI

/// The bodies of the machines ``ComputerDrawing`` draws, in the units of ``ComputerFrame/canvas``. Light falls from above on all of them.
struct ComputerPainter {
    let context: GraphicsContext

    func paint(_ frame: ComputerFrame) {
        switch frame {
        case .macBook, .olderMacBook: olderMacBook()
        case .iMac: iMac()
        case .macMini: macMini()
        case .windowsPC: windowsPC()
        }
    }
}

// MARK: - Machines

extension ComputerPainter {
    private func olderMacBook() {
        fill(rounded(CGRect(x: 10, y: 1, width: 220, height: 149), 8), Paint(0.80, 0.46))
        fill(rounded(CGRect(x: 11.1, y: 2.1, width: 217.8, height: 147.4), 7), Paint(0.02))
        camera(at: CGPoint(x: 120, y: 7.6))
        fill(CGRect(x: 26, y: 147.6, width: 188, height: 1.6), Paint(0.13, 0.05))

        let base = CGRect(x: 0, y: 149, width: 240, height: 7)
        let deck = UnevenRoundedRectangle(bottomLeadingRadius: 5, bottomTrailingRadius: 5, style: .continuous).path(in: base)
        // The ends of the deck curve away from the light.
        fill(deck, Paint([0.42, 0.78, 0.84, 0.84, 0.78, 0.42], at: [0, 0.05, 0.3, 0.7, 0.95, 1], isAcross: true))
        fill(deck, Paint([0, 0, 0.42], at: [0, 0.35, 1], isShade: true))
        fill(CGRect(x: 0, y: 149, width: 240, height: 0.7), Paint(0.95))
        let scoop = CGRect(x: 103, y: 149, width: 34, height: 3)
        fill(UnevenRoundedRectangle(bottomLeadingRadius: 3, bottomTrailingRadius: 3, style: .continuous).path(in: scoop), Paint(0.34, 0.60))
    }

    private func iMac() {
        var stand = Path()
        stand.move(to: CGPoint(x: 98, y: 126))
        stand.addLine(to: CGPoint(x: 142, y: 126))
        stand.addQuadCurve(to: CGPoint(x: 148, y: 152.4), control: CGPoint(x: 142.6, y: 143))
        stand.addLine(to: CGPoint(x: 92, y: 152.4))
        stand.addQuadCurve(to: CGPoint(x: 98, y: 126), control: CGPoint(x: 97.4, y: 143))
        fill(stand, Paint([0.50, 0.74, 0.80, 0.74, 0.50], at: [0, 0.22, 0.5, 0.78, 1], isAcross: true))
        // The display's own shadow on its stand.
        fill(stand, Paint([0.55, 0.12, 0], at: [0.08, 0.42, 0.8], isShade: true))
        foot(CGRect(x: 82, y: 152, width: 76, height: 3.2))

        let body = CGRect(x: 20, y: 1, width: 200, height: 128)
        fill(rounded(body, 6), Paint([0.70, 0.82, 0.62], at: [0, 0.86, 1]))
        let glass = CGRect(x: 20.8, y: 1.8, width: 198.4, height: 111.4)
        fill(UnevenRoundedRectangle(topLeadingRadius: 5.3, topTrailingRadius: 5.3, style: .continuous).path(in: glass), Paint(0.02))
        camera(at: CGPoint(x: 120, y: 4.5))
        fill(CGRect(x: 20.8, y: 113.2, width: 198.4, height: 0.6), Paint(0.95))
        let logo = context.resolve(Image(systemName: "apple.logo").renderingMode(.template))
        var dark = context
        dark.addFilter(.colorMultiply(Color(white: 0.12)))
        dark.draw(logo, in: CGRect(x: 116.3, y: 116.4, width: 7.4, height: 8.8))
    }

    /// The top face turned to us, with the front edge and its ports under it.
    private func macMini() {
        let front = rounded(CGRect(x: 50, y: 14, width: 140, height: 141), 31)
        fill(front, Paint([0.30, 0.56, 0.62, 0.56, 0.30], at: [0, 0.2, 0.5, 0.8, 1], isAcross: true))
        fill(front, Paint([0, 0.10, 0.42], at: [0.9, 0.95, 1], isShade: true))
        for x in [92.0, 104.0] { fill(rounded(CGRect(x: x, y: 149, width: 7, height: 2.4), 1.2), Paint(0.07, 0.16)) }
        fill(Path(ellipseIn: CGRect(x: 144, y: 149, width: 2.4, height: 2.4)), Paint(0.07, 0.16))
        fill(Path(ellipseIn: CGRect(x: 135.4, y: 149.6, width: 1.3, height: 1.3)), Paint(0.95))

        fill(rounded(CGRect(x: 50, y: 5, width: 140, height: 140), 31), Paint(0.90, 0.58))
        fill(rounded(CGRect(x: 50.9, y: 5.9, width: 138.2, height: 138.2), 30.1), Paint([0.78, 0.69, 0.57], at: [0, 0.45, 1], isSlanted: true))
    }

    private func windowsPC() {
        var neck = Path()
        neck.move(to: CGPoint(x: 66, y: 124))
        neck.addLine(to: CGPoint(x: 90, y: 124))
        neck.addQuadCurve(to: CGPoint(x: 95, y: 152.4), control: CGPoint(x: 90.6, y: 144))
        neck.addLine(to: CGPoint(x: 61, y: 152.4))
        neck.addQuadCurve(to: CGPoint(x: 66, y: 124), control: CGPoint(x: 65.4, y: 144))
        fill(neck, Paint([0.16, 0.32, 0.37, 0.32, 0.16], at: [0, 0.22, 0.5, 0.78, 1], isAcross: true))
        fill(neck, Paint([0.6, 0.1, 0], at: [0.1, 0.45, 0.8], isShade: true))
        foot(CGRect(x: 46, y: 151.8, width: 64, height: 3.4), Paint(0.46, 0.20))
        fill(rounded(CGRect(x: 2, y: 28, width: 152, height: 99), 4.5), Paint(0.42, 0.20))
        fill(rounded(CGRect(x: 2.8, y: 28.8, width: 150.4, height: 97.4), 3.8), Paint(0.03, 0.09))
        fill(rounded(CGRect(x: 72, y: 124, width: 12, height: 0.9), 0.45), Paint(0.38))
        tower()
    }

    private func tower() {
        for x in [168.0, 220.0] { fill(rounded(CGRect(x: x, y: 151, width: 12, height: 4.2), 1.5), Paint(0.05)) }
        fill(rounded(CGRect(x: 162, y: 8, width: 76, height: 144.6), 5.5), Paint(0.46, 0.18))
        fill(rounded(CGRect(x: 162.8, y: 8.8, width: 74.4, height: 143), 4.8), Paint([0.13, 0.20, 0.20, 0.13], at: [0, 0.12, 0.88, 1], isAcross: true))

        // The strip with the power button and the sockets.
        fill(Path(ellipseIn: CGRect(x: 170, y: 15.4, width: 9, height: 9)), Paint(0.40, 0.20))
        fill(Path(ellipseIn: CGRect(x: 170.8, y: 16.2, width: 7.4, height: 7.4)), Paint(0.10, 0.16))
        fill(Path(ellipseIn: CGRect(x: 173.6, y: 19, width: 1.8, height: 1.8)), Paint(0.95))
        for x in [203.0, 215.0] { fill(rounded(CGRect(x: x, y: 18, width: 8.6, height: 3.8), 0.8), Paint(0.03, 0.08)) }
        fill(Path(ellipseIn: CGRect(x: 227.4, y: 18, width: 3.8, height: 3.8)), Paint(0.03, 0.08))

        let mesh = CGRect(x: 169, y: 31, width: 62, height: 113)
        fill(rounded(mesh, 3), Paint(0.05, 0.09))
        var holes = Path()
        for row in 0..<28 {
            for column in 0..<15 {
                let x = mesh.minX + 3 + CGFloat(column) * 4 + (row.isMultiple(of: 2) ? 0 : 2)
                guard x + 1.7 < mesh.maxX - 1 else { continue }
                holes.addEllipse(in: CGRect(x: x, y: mesh.minY + 2.4 + CGFloat(row) * 3.95, width: 1.7, height: 1.7))
            }
        }
        fill(holes, Paint(0.27, 0.17))
    }
}

// MARK: - Parts

extension ComputerPainter {
    /// A gradient of greys: down the part, across it, or from corner to corner. A shade is black at those opacities.
    private struct Paint {
        var stops: [Gradient.Stop]
        var isAcross = false
        var isSlanted = false

        init(_ top: Double, _ bottom: Double? = nil) {
            stops = [.init(color: Color(white: top), location: 0), .init(color: Color(white: bottom ?? top), location: 1)]
        }

        init(_ values: [Double], at locations: [CGFloat], isAcross: Bool = false, isSlanted: Bool = false, isShade: Bool = false) {
            stops = zip(values, locations).map { value, location in
                .init(color: isShade ? .black.opacity(value) : Color(white: value), location: location)
            }
            self.isAcross = isAcross
            self.isSlanted = isSlanted
        }
    }

    private func rounded(_ rect: CGRect, _ radius: CGFloat) -> Path {
        Path(roundedRect: rect, cornerRadius: radius, style: .continuous)
    }

    private func fill(_ rect: CGRect, _ paint: Paint) { fill(Path(rect), paint) }

    private func fill(_ path: Path, _ paint: Paint) {
        let box = path.boundingRect
        let start = CGPoint(x: paint.isAcross || paint.isSlanted ? box.minX : box.midX, y: paint.isAcross ? box.midY : box.minY)
        let end = CGPoint(x: paint.isAcross || paint.isSlanted ? box.maxX : box.midX, y: paint.isAcross ? box.midY : box.maxY)
        context.fill(path, with: .linearGradient(Gradient(stops: paint.stops), startPoint: start, endPoint: end))
    }

    private func camera(at point: CGPoint) {
        fill(Path(ellipseIn: CGRect(x: point.x - 1.1, y: point.y - 1.1, width: 2.2, height: 2.2)), Paint(0.16))
        fill(Path(ellipseIn: CGRect(x: point.x - 0.5, y: point.y - 0.5, width: 1, height: 1)), Paint(0.30))
    }

    private func foot(_ rect: CGRect, _ paint: Paint = Paint(0.88, 0.50)) {
        fill(UnevenRoundedRectangle(topLeadingRadius: 2.4, bottomLeadingRadius: 1, bottomTrailingRadius: 1, topTrailingRadius: 2.4, style: .continuous).path(in: rect), paint)
    }
}
