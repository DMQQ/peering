import SwiftUI
import WidgetKit

/// Scheduled agent runs: which is running now, how the last one ended, and when the next starts.
struct RoutinesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PeeringRoutines", provider: RoutinesProvider()) { entry in
            FamilyReader { family in
                RoutinesView(entry: entry, family: family)
                    .peeringWidgetContainer { WidgetBackdrop() }
            }
        }
        .configurationDisplayName("Routines")
        .description("Running and last results of your scheduled agent runs.")
        .supportedFamilies([.systemMedium, .accessoryRectangular])
    }
}

private struct RoutinesProvider: TimelineProvider {
    func placeholder(in context: Context) -> RoutinesEntry { RoutinesEntry(date: Date(), routines: []) }

    func getSnapshot(in context: Context, completion: @escaping (RoutinesEntry) -> Void) {
        completion(RoutinesEntry(date: Date(), routines: SharedStore.routines))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<RoutinesEntry>) -> Void) {
        completion(Timeline(entries: [RoutinesEntry(date: Date(), routines: SharedStore.routines)], policy: .never))
    }
}

struct RoutinesEntry: TimelineEntry {
    let date: Date
    let routines: [SharedStore.RoutineSummary]
}

struct RoutinesView: View {
    let entry: RoutinesEntry
    let family: WidgetFamily

    var body: some View {
        if family == .accessoryRectangular { rectangular } else { medium }
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Routines").font(.headline)
            if let top = entry.routines.first {
                Text(top.name).font(.caption).lineLimit(1)
                Text(status(top)).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            } else {
                Text("None yet").font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetURL(URL(string: "peering://connect"))
    }

    private var medium: some View {
        WidgetSplit(heading: WidgetHeading(title: String(localized: "Routines"), systemImage: "clock.arrow.circlepath")) {
            if let lead {
                WidgetHero(figure: lead.name, detail: status(lead))
            } else {
                WidgetHero(figure: String(localized: "None yet"), detail: String(localized: "Open Agents and add a routine to run an agent while you are away."))
            }
        } rows: {
            ForEach(entry.routines.filter { $0.id != lead?.id }.prefix(2)) { routine in
                WidgetRow(title: routine.name, subtitle: status(routine), dot: dotColor(routine))
            }
        }
    }

    /// The routine running now, or else the enabled one due soonest, or else the first.
    private var lead: SharedStore.RoutineSummary? {
        entry.routines.first { $0.outcome == .running }
            ?? entry.routines.filter { $0.isEnabled && $0.nextRunAt != nil }.min { ($0.nextRunAt ?? .distantFuture) < ($1.nextRunAt ?? .distantFuture) }
            ?? entry.routines.first
    }

    private func dotColor(_ routine: SharedStore.RoutineSummary) -> Color {
        switch routine.outcome {
        case .running: WidgetStyle.state
        case .failed: WidgetStyle.danger
        default: WidgetStyle.quiet
        }
    }

    private func status(_ routine: SharedStore.RoutineSummary) -> String {
        guard routine.isEnabled else { return String(localized: "Off") }
        switch routine.outcome {
        case .running: return String(localized: "Running")
        case .failed: return String(localized: "Failed")
        case .stopped: return String(localized: "Stopped")
        case .skipped: return String(localized: "Skipped")
        case .succeeded, .neverRun:
            guard let next = routine.nextRunAt else { return routine.outcome == .succeeded ? String(localized: "Done") : String(localized: "Not run yet") }
            return String(localized: "Next \(next.formatted(.relative(presentation: .named)))")
        }
    }
}
