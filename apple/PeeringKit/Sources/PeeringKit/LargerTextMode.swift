/// Picks the display mode that draws a Mac's screen larger while a phone watches, the way "Larger Text" does in the
/// Displays settings: fewer points on the same shape, still at twice the pixels so text stays sharp.
public enum LargerTextMode {
    public struct Mode: Equatable, Sendable {
        public let pointWidth: Int
        public let pointHeight: Int
        public let pixelWidth: Int
        public let pixelHeight: Int

        public init(pointWidth: Int, pointHeight: Int, pixelWidth: Int, pixelHeight: Int) {
            self.pointWidth = pointWidth
            self.pointHeight = pointHeight
            self.pixelWidth = pixelWidth
            self.pixelHeight = pixelHeight
        }

        var isRetina: Bool { pixelWidth == pointWidth * 2 && pixelHeight == pointHeight * 2 }
        var aspect: Double { Double(pointWidth) / Double(pointHeight) }
    }

    /// At most this share of the current width: about a third larger, enough to read on a phone without crowding the Mac.
    static let targetShare = 0.78

    public static func choose(current: Mode, among candidates: [Mode]) -> Mode? {
        let smaller = candidates.filter {
            $0.isRetina && $0.pointWidth < current.pointWidth && abs($0.aspect - current.aspect) < 0.02
        }
        let ceiling = Double(current.pointWidth) * targetShare
        let nearTarget = smaller.filter { Double($0.pointWidth) <= ceiling }.max { $0.pointWidth < $1.pointWidth }
        return nearTarget ?? smaller.min { $0.pointWidth < $1.pointWidth }
    }
}
