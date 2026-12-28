//
//  GridPicture.swift
//  PeeringUITests
//
//  A picture for the pretend Mac whose every part says where on the Mac it is, and the reading of
//  a screenshot of it: where the app has drawn the picture, found without knowing how it decides.
//

import UIKit
import XCTest

/// 2880 × 1800 as 16 × 10 flat squares. A square's red says its column, its green its row.
enum GridPicture {
    static let columns = 16
    static let rows = 10
    private static let size = CGSize(width: 2880, height: 1800)
    /// A mid value, so a sheet's tone or a glass tint over the picture moves it out of reach and is not read as the picture.
    private static let blue = 128
    private static let tolerance = 4

    private static func red(column: Int) -> Int { 30 + 14 * column }
    private static func green(row: Int) -> Int { 30 + 22 * row }

    /// Written to the runner's temporary folder, which the app can read on a simulator.
    static func file() throws -> String {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        let side = size.width / CGFloat(columns)
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            for column in 0..<columns {
                for row in 0..<rows {
                    UIColor(red: CGFloat(red(column: column)) / 255, green: CGFloat(green(row: row)) / 255, blue: CGFloat(blue) / 255, alpha: 1).setFill()
                    context.fill(CGRect(x: CGFloat(column) * side, y: CGFloat(row) * side, width: side, height: side))
                }
            }
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("touch-mapping-grid.png")
        try XCTUnwrap(image.pngData()).write(to: url, options: .atomic)
        return url.path
    }

    struct Unreadable: Error {
        let what: String
    }

    /// A screenshot, read for the squares it shows.
    struct Shot {
        private var bytes: [UInt8]
        private let width: Int
        private let height: Int
        private let pixelsPerPoint: CGFloat

        init(_ screenshot: XCUIScreenshot, screenWidth: CGFloat) throws {
            let image = try XCTUnwrap(screenshot.image.cgImage)
            let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
            width = image.width
            height = image.height
            pixelsPerPoint = CGFloat(image.width) / screenWidth
            bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
            let isDrawn = bytes.withUnsafeMutableBytes { buffer in
                guard let context = CGContext(
                    data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                    space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                ) else { return false }
                context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
                return true
            }
            guard isDrawn else { throw Unreadable(what: "The screenshot could not be drawn into a bitmap") }
        }

        /// The square drawn at a pixel, nil where anything else is: chrome, the backdrop, or two squares blended at an edge.
        private func square(x: Int, y: Int) -> (column: Int, row: Int)? {
            let offset = (y * width + x) * 4
            let red = Int(bytes[offset]), green = Int(bytes[offset + 1])
            let column = (red - GridPicture.red(column: 0) + 7) / 14
            let row = (green - GridPicture.green(row: 0) + 11) / 22
            guard (0..<columns).contains(column), (0..<rows).contains(row),
                  abs(red - GridPicture.red(column: column)) <= tolerance,
                  abs(green - GridPicture.green(row: row)) <= tolerance,
                  abs(Int(bytes[offset + 2]) - blue) <= tolerance
            else { return nil }
            return (column, row)
        }

        /// Where one square gives way to the next along a line of pixels: the number of the square that starts there, and where.
        private func edges(over count: Int, square: (Int) -> Int?) -> [(square: Int, pixel: CGFloat)] {
            var found: [(square: Int, pixel: CGFloat)] = []
            var last: (square: Int, pixel: Int)?
            for pixel in 0..<count {
                guard let now = square(pixel) else { continue }
                // Scaling blends a few pixels across an edge. A longer gap is something drawn over the picture, and the edge under it is not guessed at.
                if let last, now == last.square + 1, pixel - last.pixel <= 8 {
                    found.append((now, CGFloat(last.pixel + pixel + 1) / 2))
                }
                last = (now, pixel)
            }
            return found
        }

        /// Where the picture starts and how long it is along a line: the scale from the two edges furthest apart, placed by the edge nearest `pixel`.
        /// Nil unless every edge found stands where that says, so a line read through something drawn over the picture is refused, not trusted.
        private func span(near pixel: CGFloat, edges: [(square: Int, pixel: CGFloat)], squares: Int) -> (start: CGFloat, length: CGFloat)? {
            guard let first = edges.first, let last = edges.last, last.square > first.square,
                  let nearest = edges.min(by: { abs($0.pixel - pixel) < abs($1.pixel - pixel) })
            else { return nil }
            let side = (last.pixel - first.pixel) / CGFloat(last.square - first.square)
            let start = nearest.pixel - CGFloat(nearest.square) * side
            guard edges.allSatisfy({ abs(start + CGFloat($0.square) * side - $0.pixel) <= 2 }) else { return nil }
            return (start, side * CGFloat(squares))
        }

        /// The picture's frame in points, the parts off the glass or under a sheet included, read on the row and the column through `point`.
        func pictureFrame(through point: CGPoint) -> CGRect? {
            let x = min(max(Int(point.x * pixelsPerPoint), 0), width - 1)
            let y = min(max(Int(point.y * pixelsPerPoint), 0), height - 1)
            guard let across = span(near: point.x * pixelsPerPoint, edges: edges(over: width) { square(x: $0, y: y)?.column }, squares: columns),
                  let down = span(near: point.y * pixelsPerPoint, edges: edges(over: height) { square(x: x, y: $0)?.row }, squares: rows)
            else { return nil }
            return CGRect(x: across.start / pixelsPerPoint, y: down.start / pixelsPerPoint, width: across.length / pixelsPerPoint, height: down.length / pixelsPerPoint)
        }

        /// The part of the glass that shows the picture, in points. Only rows that are mostly picture count: a sliver seen past a sheet's rounded corner is nowhere to tap.
        var visiblePicture: CGRect? {
            var rows: [(y: Int, left: Int, right: Int, count: Int)] = []
            for y in stride(from: 0, to: height, by: 3) {
                let shown = stride(from: 0, to: width, by: 3).filter { square(x: $0, y: y) != nil }
                if let left = shown.first, let right = shown.last { rows.append((y, left, right, shown.count)) }
            }
            let widest = rows.map(\.count).max() ?? 0
            let full = rows.filter { $0.count * 2 >= widest }
            guard let top = full.first?.y, let bottom = full.last?.y, let left = full.map(\.left).min(), let right = full.map(\.right).max(),
                  right > left, bottom > top
            else { return nil }
            return CGRect(
                x: CGFloat(left) / pixelsPerPoint, y: CGFloat(top) / pixelsPerPoint,
                width: CGFloat(right - left) / pixelsPerPoint, height: CGFloat(bottom - top) / pixelsPerPoint
            )
        }
    }
}
