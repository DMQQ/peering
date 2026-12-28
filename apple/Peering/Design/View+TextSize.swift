import SwiftUI

extension DynamicTypeSize {
    /// As large as the controls over the Mac's picture are drawn. They sit in glass of a fixed size (a 56 point pill, a 54 point rail) and cannot grow without covering the picture, so past this size they stay put and reading content carries the setting.
    static let largestOverPicture = DynamicTypeSize.xxxLarge

    /// As large as a notice or a list laid over one of the app's own pages is drawn. It covers a screen in use, and at the largest size the file offer took a third of it.
    static let largestOverPage = DynamicTypeSize.accessibility2
}

extension View {
    /// For the status pill, the dock, the rails and the keys they open: text follows the person's size up to ``DynamicTypeSize/largestOverPicture`` and no further.
    func chromeTextSize() -> some View {
        dynamicTypeSize(...DynamicTypeSize.largestOverPicture)
    }

    /// A size chosen in points that still follows the text size setting: exactly `size` at the default setting, and scaled as `style` is at every other.
    func scaledFont(
        size: CGFloat,
        weight: Font.Weight = .regular,
        design: Font.Design = .default,
        relativeTo style: Font.TextStyle = .body
    ) -> some View {
        modifier(ScaledSystemFont(size: ScaledMetric(wrappedValue: size, relativeTo: style), weight: weight, design: design))
    }
}

private struct ScaledSystemFont: ViewModifier {
    @ScaledMetric var size: CGFloat
    let weight: Font.Weight
    let design: Font.Design

    init(size: ScaledMetric<CGFloat>, weight: Font.Weight, design: Font.Design) {
        _size = size
        self.weight = weight
        self.design = design
    }

    func body(content: Content) -> some View {
        content.font(.system(size: size, weight: weight, design: design))
    }
}
