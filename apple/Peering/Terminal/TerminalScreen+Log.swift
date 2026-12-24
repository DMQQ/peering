import PeeringKit
import RemoteCore
import SSHCore
import SwiftUI

extension TerminalScreen {
    /// A `ZStack` rather than a `Group`, so the two states can cross-fade.
    func output(_ terminal: RemoteTerminal) -> some View {
        ZStack {
            if terminal.output.isEmpty, terminal.isRunning {
                TerminalStarting()
                    .transition(.opacity)
            } else {
                log(terminal)
                    .transition(.opacity)
            }
        }
        .animation(Motion.tap, value: terminal.output.isEmpty)
    }

    func log(_ terminal: RemoteTerminal) -> some View {
        ScrollViewReader { reader in
            // Two scroll views rather than one two-axis one: `scrollTo(anchor: .bottom)` on a two-axis view also walked the view rightward on every line.
            ScrollView(.vertical) {
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(coloured(terminal))
                        .font(.system(size: fontSize, design: .monospaced))
                        .textSelection(.enabled)
                        // Lines are not wrapped, so output lines up in columns.
                        .fixedSize(horizontal: true, vertical: false)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .padding(12)
                        .overlay(alignment: .bottomLeading) {
                            if terminal.isRunning, let cursor = terminal.screen.cursor {
                                TerminalCursor(cursor: cursor, fontSize: fontSize, inset: 12)
                            }
                        }
                }
                // A one-point view at the end of the text is the scroll target, not the text itself, whose width dragged the view sideways.
                Color.clear.frame(height: 1).id("terminal-end")
            }
            // Not `.defaultScrollAnchor(.bottom)`: it pins the anchor as content grows, so every redraw dragged the view down.
            .onScrollGeometryChange(for: Bool.self) { geometry in
                let fromBottom = geometry.contentSize.height
                    - (geometry.contentOffset.y + geometry.containerSize.height)
                return fromBottom <= Self.bottomSlack
            } action: { _, atBottom in
                stickToBottom = atBottom
            }
            // Dragging the history puts the keyboard away.
            .scrollDismissesKeyboard(.interactively)
            // Pressing the output raises the keyboard, since typing is what comes next; long press still selects.
            .onTapGesture { isTyping = true }
            .onChange(of: terminal.output.count) { _, _ in
                guard stickToBottom || isTyping else { return }
                reader.scrollTo("terminal-end", anchor: .bottom)
            }
            .task {
                reader.scrollTo("terminal-end", anchor: .bottom)
            }
            .background {
                // The Mac is told the terminal's size, measured on the log (not the key strip or input row), or shells run at the default 80x24.
                GeometryReader { geometry in
                    Color.clear.onChange(of: geometry.size, initial: true) { _, size in
                        applySize(size, to: terminal)
                        // The keyboard takes height from the bottom, which is where the typing lands.
                        if isTyping { reader.scrollTo("terminal-end", anchor: .bottom) }
                    }
                }
            }
        }
    }

    /// Not zero: a scroll view rarely lands exactly on the edge.
    static let bottomSlack: CGFloat = 24

    /// Reported, not kept: rows only grow, which keeps the keyboard from resizing a terminal.
    func applySize(_ size: CGSize, to terminal: RemoteTerminal) {
        guard size.width > 0, size.height > 0 else { return }
        #if DEBUG
        TerminalTrace.write(["k": "apply", "w": size.width, "h": size.height, "font": fontSize, "c": TerminalMetrics.columns(forWidth: size.width, fontSize: fontSize), "r": TerminalMetrics.rows(forHeight: size.height, fontSize: fontSize)])
        #endif
        model.resizeTerminal(
            terminal.id,
            columns: TerminalMetrics.columns(forWidth: size.width, fontSize: fontSize),
            rows: TerminalMetrics.rows(forHeight: size.height, fontSize: fontSize)
        )
    }

    /// Rendered through ``TerminalScreen`` (not the line-based sanitizer) so cursor addressing and the shell's colours work.
    func coloured(_ terminal: RemoteTerminal) -> AttributedString {
        guard !terminal.output.isEmpty else {
            // Only reached by a terminal that stopped without printing; the running-and-empty case is ``TerminalStarting``.
            return AttributedString(terminal.isRunning ? String(localized: "Starting login shell…") : String(localized: "Nothing was printed."))
        }

        return TerminalPalette.attributed(terminal.screen.styled, fontSize: fontSize)
    }
}
