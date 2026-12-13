import RemoteCore
import SwiftUI

#if DEBUG
/// What the phone sent its Mac, kept only while the UI tests run against the pretend Mac. A test reads it to prove a tap on screen became the right command, which no assertion on a view can show.
@Observable
@MainActor
final class SentCommandLog {
    static let shared = SentCommandLog()

    /// Enough for any one test's assertions; older lines go.
    private static let capacity = 40

    private(set) var lines: [String] = []

    func record(_ command: RemoteCommand) {
        guard AgentSeed.wantsFakeMac else { return }
        lines.append(Self.line(for: command))
        if lines.count > Self.capacity { lines.removeFirst(lines.count - Self.capacity) }
    }

    /// `keyDown 123 command shift`: stable words for a test to match, modifiers in a fixed order.
    static func line(for command: RemoteCommand) -> String {
        switch command {
        case .keyDown(let keyCode, let modifiers): (["keyDown \(keyCode)"] + names(of: modifiers)).joined(separator: " ")
        case .keyUp(let keyCode, let modifiers): (["keyUp \(keyCode)"] + names(of: modifiers)).joined(separator: " ")
        case .mouseMove(let point): "mouseMove \(point.x.formatted(Self.coordinate)) \(point.y.formatted(Self.coordinate))"
        case .mouseDown(let button): "mouseDown \(button)"
        case .mouseUp(let button): "mouseUp \(button)"
        default: String(describing: command)
        }
    }

    /// Fixed digits and a point whatever the simulator's locale, for a test to parse.
    private static let coordinate = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(4)).locale(Locale(identifier: "en_US_POSIX")).grouping(.never)

    private static let modifierNames: [(Modifiers, String)] = [
        (.command, "command"), (.shift, "shift"), (.option, "option"), (.control, "control"), (.topRowAction, "topRow"),
    ]

    private static func names(of modifiers: Modifiers) -> [String] {
        modifierNames.filter { modifiers.contains($0.0) }.map(\.1)
    }
}

/// One invisible element whose label is the log, so a UI test can read it with `app.otherElements["debug.sentCommands"]`.
private struct SentCommandLogProbe: View {
    var body: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .accessibilityElement()
            .accessibilityIdentifier("debug.sentCommands")
            .accessibilityLabel(Text(verbatim: SentCommandLog.shared.lines.joined(separator: "\n")))
            .allowsHitTesting(false)
    }
}
#endif

extension View {
    /// Shows the sent-command log to UI tests run against the pretend Mac; nothing in any other build or launch.
    @ViewBuilder
    func exposesSentCommandsToUITests() -> some View {
        #if DEBUG
        if AgentSeed.wantsFakeMac {
            overlay(alignment: .topLeading) { SentCommandLogProbe() }
        } else {
            self
        }
        #else
        self
        #endif
    }
}
