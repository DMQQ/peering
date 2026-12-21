/// Picks the display mode that draws a Mac's screen larger while a phone watches, the way "Larger Text" does in the
/// Displays settings: fewer points on the same shape, still at twice the pixels so text stays sharp. The phone picks how many modes to step.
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

    /// Modes within this share of a kept one's width are the same step. A Mac lists a 16:10 and a notch-shaped mode at almost every width, and two steps that look alike are a slider that does nothing.
    private static let sameStepShare = 0.03

    /// The sharp modes that draw this screen larger, nearest first: twice the pixels, fewer points, a shape near the current one. Of two modes at about one size the one shaped like the current wins.
    public static func larger(than current: Mode, among candidates: [Mode]) -> [Mode] {
        let nearer = candidates
            .filter { $0.isRetina && $0.pointWidth < current.pointWidth && abs($0.aspect - current.aspect) < 0.07 }
            .sorted {
                if $0.pointWidth != $1.pointWidth { return $0.pointWidth > $1.pointWidth }
                return abs($0.aspect - current.aspect) < abs($1.aspect - current.aspect)
            }
        var kept: [Mode] = []
        for mode in nearer {
            if let last = kept.last, Double(mode.pointWidth) > Double(last.pointWidth) * (1 - sameStepShare) { continue }
            kept.append(mode)
        }
        return kept
    }

    /// `step` counts modes away from the current one: 1 is the next larger, and past the last it stays on the last. 0 is no change.
    public static func choose(current: Mode, among candidates: [Mode], step: Int) -> Mode? {
        guard step > 0 else { return nil }
        let options = larger(than: current, among: candidates)
        return options.isEmpty ? nil : options[min(step, options.count) - 1]
    }
}
