import SwiftUI
import UIKit

/// **No wrap is a text container as wide as its longest line.** An unbounded width leaves the content size at the view's own width and nothing scrolls sideways, so the container is measured once unbounded, then given that finite width.
///
/// TextKit 1 from the start: asking a TextKit 2 view for its `layoutManager` rebuilds the container with default settings, which silently undid the width and left the text wrapping.
/// The text view clamps its content width to its bounds even when the container is wider, so that width is enforced here.
final class SidewaysTextView: UITextView {
    var minimumContentWidth: CGFloat = 0

    override var contentSize: CGSize {
        get { super.contentSize }
        set { super.contentSize = CGSize(width: max(newValue.width, minimumContentWidth), height: newValue.height) }
    }
}

struct MonospacedTextSurface: UIViewRepresentable {
    let text: String
    var onEdit: ((String) -> Void)?
    var wraps: Bool = true
    var fontSize: CGFloat = 12
    /// The bars the surface is drawn under. A text view whose SwiftUI parent ignores the safe area measures none of it, so the first line sat behind the header until the file was scrolled.
    var barInsets: UIEdgeInsets = .zero

    func makeUIView(context: Context) -> UITextView {
        let view = SidewaysTextView(usingTextLayoutManager: false)
        view.delegate = context.coordinator
        view.isSelectable = true
        view.font = .monospacedSystemFont(ofSize: fontSize, weight: .regular)
        view.textColor = UIColor(ColorPalette.ink)
        view.tintColor = UIColor(ColorPalette.accent)
        view.backgroundColor = .clear
        // Under the glass bars the view is told it has a safe area, and UIKit would add it to the inset set from `barInsets`, doubling the gap above the text.
        view.contentInsetAdjustmentBehavior = .never
        view.textContainerInset = UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
        view.textContainer.lineFragmentPadding = 0
        view.keyboardAppearance = .dark
        view.keyboardDismissMode = .interactive
        // A config file or script: autocorrection, smart quotes and capitals change what it means.
        view.autocorrectionType = .no
        view.autocapitalizationType = .none
        view.spellCheckingType = .no
        view.smartQuotesType = .no
        view.smartDashesType = .no
        view.smartInsertDeleteType = .no
        view.keyboardType = .asciiCapable
        view.text = text
        view.isEditable = onEdit != nil
        Self.applyWrapping(wraps, to: view)
        context.coordinator.appliedWraps = wraps
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.onEdit = onEdit

        // Load-bearing guard: assigning the text sends the caret to the start, so assigning on every keystroke would throw it to the top of the file.
        if view.text != text {
            view.text = text
            if !wraps { Self.applyWrapping(false, to: view) }
        }

        if view.contentInset != barInsets {
            let atTop = view.contentOffset.y <= -view.contentInset.top + 1
            view.contentInset = barInsets
            view.verticalScrollIndicatorInsets = barInsets
            if atTop { view.contentOffset.y = -barInsets.top }
        }

        let editable = onEdit != nil
        if view.isEditable != editable { view.isEditable = editable }

        // Only on a change: touching the container re-lays the whole file out, a jumping caret on every keystroke. Tracks what was last applied so the view and this flag cannot disagree.
        if context.coordinator.appliedWraps != wraps {
            context.coordinator.appliedWraps = wraps
            Self.applyWrapping(wraps, to: view)
        }
    }

    fileprivate static func applyWrapping(_ wraps: Bool, to view: UITextView) {
        let container = view.textContainer
        let unbounded = CGFloat.greatestFiniteMagnitude
        // Laid out lazily, a text view keeps re-estimating its content size while it scrolls, and each estimate resizes the view that draws the text: sideways, lines were cut short until the next pass. Unwrapped text is laid out whole below anyway.
        view.layoutManager.allowsNonContiguousLayout = wraps
        if wraps {
            container.widthTracksTextView = true
            container.size = CGSize(width: max(view.bounds.width - view.textContainerInset.left - view.textContainerInset.right, 0), height: unbounded)
            (view as? SidewaysTextView)?.minimumContentWidth = 0
            // Going back from no wrap: the text view keeps the wide layout and content size it had until told to throw them away, so the lines stayed long and the toggle seemed to work once.
            view.layoutManager.invalidateLayout(forCharacterRange: NSRange(location: 0, length: view.textStorage.length), actualCharacterRange: nil)
            view.contentSize = CGSize(width: view.bounds.width, height: view.contentSize.height)
            view.contentOffset.x = 0
            view.setNeedsLayout()
            view.layoutIfNeeded()
            return
        }
        container.widthTracksTextView = false
        container.size = CGSize(width: unbounded, height: unbounded)
        view.layoutManager.ensureLayout(for: container)
        let longest = view.layoutManager.usedRect(for: container).width
        let visible = view.bounds.width - view.textContainerInset.left - view.textContainerInset.right
        let width = max(longest.rounded(.up), visible)
        container.size = CGSize(width: width, height: unbounded)
        if let sideways = view as? SidewaysTextView {
            sideways.minimumContentWidth = width + view.textContainerInset.left + view.textContainerInset.right
            sideways.contentSize = sideways.contentSize
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(onEdit: onEdit) }

    final class Coordinator: NSObject, UITextViewDelegate {
        var onEdit: ((String) -> Void)?
        var appliedWraps: Bool?

        init(onEdit: ((String) -> Void)?) {
            self.onEdit = onEdit
        }

        func textViewDidChange(_ textView: UITextView) {
            onEdit?(textView.text)
            if appliedWraps == false { MonospacedTextSurface.applyWrapping(false, to: textView) }
        }
    }
}
