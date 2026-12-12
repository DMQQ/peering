/// How tall a session panel stands: its own height while that fits under the ceiling, else the ceiling, where its
/// contents scroll. Measured from one copy of the contents, so the capped measurement is asked for only when needed.
public enum PanelHeight {
    public static func resolve(natural: Double, ceiling: Double, capped: () -> Double) -> Double {
        if natural <= ceiling { return natural }
        return min(capped(), ceiling)
    }
}
