import CoreGraphics

/// Packs pictures of different shapes into rows that fill the width, each row as tall as its pictures allow, as Mission Control lays windows out.
public enum JustifiedRows {
    public struct Row: Equatable {
        public let indices: Range<Int>
        public let height: CGFloat
    }

    /// A row that would shrink below this share of its target to take one more picture hands that picture to the next row instead.
    static let shrinkLimit: CGFloat = 0.74
    /// A row left short is stretched, but never past this share of its target: a lone picture does not become a banner.
    static let stretchLimit: CGFloat = 1.25

    /// `targetHeights` is cycled row by row, so rows of different heights make the layout loose rather than a grid.
    public static func pack(aspects: [CGFloat], width: CGFloat, targetHeights: [CGFloat], gap: CGFloat) -> [Row] {
        guard width > 0, !aspects.isEmpty, !targetHeights.isEmpty else { return [] }
        var rows: [Row] = []
        var start = 0
        while start < aspects.count {
            let target = targetHeights[rows.count % targetHeights.count]
            var end = start
            var aspectSum: CGFloat = 0
            while end < aspects.count {
                let withNext = aspectSum + aspects[end]
                let natural = withNext * target + gap * CGFloat(end - start)
                if natural >= width, end > start {
                    let shrunk = (width - gap * CGFloat(end - start)) / withNext
                    if shrunk < target * shrinkLimit { break }
                }
                aspectSum = withNext
                end += 1
                if natural >= width { break }
            }
            let gaps = gap * CGFloat(end - start - 1)
            let fitted = (width - gaps) / aspectSum
            rows.append(Row(indices: start ..< end, height: min(fitted, target * stretchLimit)))
            start = end
        }
        return rows
    }
}
