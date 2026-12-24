import CoreImage
import Testing
@testable import PeeringKit

@Suite("BrandedQR")
struct BrandedQRTests {
    private let payload = "peering://host/0123456789abcdef0123456789abcdef0123456789abcdef"

    private func decode(_ image: CGImage) -> [String] {
        let detector = CIDetector(ofType: CIDetectorTypeQRCode, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])
        let features = detector?.features(in: CIImage(cgImage: image)) ?? []
        return features.compactMap { ($0 as? CIQRCodeFeature)?.messageString }
    }

    private func blackSquare() -> CGImage? {
        let context = CGContext(data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        context?.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        return context?.makeImage()
    }

    @Test("still scans with a logo covering the middle")
    func scansWithLogo() throws {
        let image = try #require(BrandedQR.image(for: payload, logo: blackSquare()))
        #expect(decode(image) == [payload])
    }

    @Test("scans without a logo")
    func scansWithoutLogo() throws {
        let image = try #require(BrandedQR.image(for: payload, logo: nil))
        #expect(decode(image) == [payload])
    }
}
