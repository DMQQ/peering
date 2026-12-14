import CoreGraphics
import Foundation
import ImageIO
import PeeringKit
import Testing
import UniformTypeIdentifiers

struct ImageDownsamplingTests {
    private func jpeg(width: Int, height: Int) throws -> Data {
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        context.setFillColor(CGColor(red: 0.2, green: 0.4, blue: 0.8, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try #require(context.makeImage())
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }

    private func size(of data: Data) throws -> (width: Int, height: Int) {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        return (image.width, image.height)
    }

    @Test func aWideWallpaperShrinksToTheLimitOnItsLongerSide() throws {
        let small = try #require(ImageDownsampling.jpeg(from: try jpeg(width: 2880, height: 1800), maxPixels: 720))
        let result = try size(of: small)
        #expect(result.width == 720)
        #expect(result.height == 450)
    }

    @Test func aPictureAlreadySmallerKeepsItsSize() throws {
        let small = try #require(ImageDownsampling.jpeg(from: try jpeg(width: 400, height: 300), maxPixels: 720))
        let result = try size(of: small)
        #expect(result.width == 400)
        #expect(result.height == 300)
    }

    @Test func bytesThatAreNotAnImageGiveNothing() {
        #expect(ImageDownsampling.jpeg(from: Data("not a picture".utf8), maxPixels: 720) == nil)
    }
}
