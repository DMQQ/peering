import CoreImage
import CoreImage.CIFilterBuiltins

/// A QR code drawn in round dots with a mark in its middle, on white with its quiet zone.
public enum BrandedQR {
    /// How much of the code's width the mark takes. The highest correction level repairs about 30% of the area; this covers about 5%.
    private static let logoShare: CGFloat = 0.22
    private static let cell: CGFloat = 18
    private static let finderSide = 7
    private static let quiet = 2

    public static func image(for payload: String, logo: CGImage?) -> CGImage? {
        guard let grid = modules(for: payload) else { return nil }
        let count = grid.count
        let side = Int(CGFloat(count + quiet * 2) * cell)
        guard let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        let white = CGColor(red: 1, green: 1, blue: 1, alpha: 1)
        let ink = CGColor(red: 0.05, green: 0.06, blue: 0.08, alpha: 1)
        context.setFillColor(white)
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))

        func rect(_ x: Int, _ y: Int, _ span: Int) -> CGRect {
            CGRect(x: CGFloat(x + quiet) * cell, y: CGFloat(side) - CGFloat(y + quiet + span) * cell, width: CGFloat(span) * cell, height: CGFloat(span) * cell)
        }

        let finders = [(0, 0), (count - finderSide, 0), (0, count - finderSide)]
        context.setFillColor(ink)
        for y in 0..<count {
            for x in 0..<count where grid[y][x] {
                if finders.contains(where: { x >= $0.0 && x < $0.0 + finderSide && y >= $0.1 && y < $0.1 + finderSide }) { continue }
                context.fillEllipse(in: rect(x, y, 1).insetBy(dx: cell * 0.04, dy: cell * 0.04))
            }
        }
        for (x, y) in finders {
            for (inset, span, radius, color) in [(0, 7, 2.0, ink), (1, 5, 1.3, white), (2, 3, 0.9, ink)] {
                context.setFillColor(color)
                context.addPath(CGPath(roundedRect: rect(x + inset, y + inset, span), cornerWidth: cell * radius, cornerHeight: cell * radius, transform: nil))
                context.fillPath()
            }
        }
        if let logo {
            let width = CGFloat(count) * cell * logoShare
            let frame = CGRect(x: (CGFloat(side) - width) / 2, y: (CGFloat(side) - width) / 2, width: width, height: width)
            context.setFillColor(white)
            context.addPath(CGPath(roundedRect: frame.insetBy(dx: -cell * 0.6, dy: -cell * 0.6), cornerWidth: cell * 2, cornerHeight: cell * 2, transform: nil))
            context.fillPath()
            context.interpolationQuality = .high
            context.draw(logo, in: frame)
        }
        return context.makeImage()
    }

    /// Dark modules by row, top first, with the generator's own margin trimmed.
    private static func modules(for payload: String) -> [[Bool]]? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(payload.utf8)
        filter.correctionLevel = "H"
        // On the CPU: a few black squares do not need a GPU pipeline compiled for them.
        let renderer = CIContext(options: [.useSoftwareRenderer: true])
        guard let output = filter.outputImage, let bitmap = renderer.createCGImage(output, from: output.extent) else { return nil }
        let width = bitmap.width, height = bitmap.height
        var pixels = [UInt8](repeating: 255, count: width * height)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let gray = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            else { return false }
            gray.draw(bitmap, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }
        let dark = (0..<height).map { y in (0..<width).map { pixels[y * width + $0] < 128 } }
        let rows = dark.indices.filter { dark[$0].contains(true) }
        let columns = (0..<width).filter { x in dark.contains { $0[x] } }
        guard let top = rows.first, let bottom = rows.last, let left = columns.first, let right = columns.last else { return nil }
        return (top...bottom).map { Array(dark[$0][left...right]) }
    }
}
