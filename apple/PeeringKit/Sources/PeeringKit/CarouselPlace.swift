/// Where an item of a carousel that goes round sits relative to the chosen one: 0 in the middle, -1 to its left, 1 to its right.
public enum CarouselPlace {
    public static func offset(of index: Int, from chosen: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        let half = count / 2
        return ((index - chosen + half) % count + count) % count - half
    }
}
