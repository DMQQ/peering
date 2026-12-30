# Not applied yet. Run from apple/ in the real tree, then copy both files to touchmap/src/apple/PeeringUITests/ and rebuild.
# 1. GridPicture.Shot.span: scale from the two edges furthest apart, anchored on the nearest edge, nil if any edge is more than 2 px off that line.
# 2. GridPicture.Shot.visiblePicture: count only rows that are mostly picture.
# 3. TouchMappingTests.visiblePicture(in:zoom:): accept the drawn width within 1 percent of fitted * zoom, not within 2 points.
p='PeeringUITests/GridPicture.swift'
s=open(p).read()
a=s.index('        /// Where the picture starts and how long it is along a line')
b=s.index('        /// The picture\'s frame in points')
s=s[:a]+'''        /// Where the picture starts and how long it is along a line: the scale from the two edges furthest apart, placed by the edge nearest `pixel`.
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

'''+s[b:]
a=s.index('        /// The part of the glass that shows the picture, in points.')
s=s[:a]+'''        /// The part of the glass that shows the picture, in points. Only rows that are mostly picture count: a sliver seen past a sheet's rounded corner is nowhere to tap.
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
'''
open(p,'w').write(s)
p='PeeringUITests/TouchMappingTests.swift'
s=open(p).read()
old='''        return try visiblePicture(in: app) { abs($0 - fitted * zoom) < 2 }'''
assert old in s
s=s.replace(old,'''        return try visiblePicture(in: app) { abs($0 / fitted - zoom) < zoom * 0.01 }''')
open(p,'w').write(s)
