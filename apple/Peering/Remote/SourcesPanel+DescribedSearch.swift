import PeeringKit
import RemoteCore
import SwiftUI

extension SourcesPanel {
    private static let describedSearchPause: Duration = .milliseconds(600)
    private static let describedSearchTimeLimit: Duration = .seconds(4)

    /// Keyed on the query, so each keystroke cancels the last ask: the model is only reached once typing pauses and no title matched.
    func searchByDescription() async {
        describedWindowIDs = []
        let groups = SourceGrouping.applicationGroups(
            applications: model.catalog?.applications ?? [],
            windows: model.catalog?.windows ?? []
        )
        let candidates = groups.flatMap { group in
            group.windows.map { WindowDescriptionSearch.Candidate(id: $0.id, title: $0.title, application: group.title) }
        }
        guard OnDeviceModel.isAvailable, !candidates.isEmpty,
              WindowDescriptionSearch.shouldAsk(query: query, substringMatches: filteredGroups.count)
        else { return }
        do { try await Task.sleep(for: Self.describedSearchPause) } catch { return }
        let answer = await OnDeviceModel.text(
            instructions: WindowDescriptionSearch.instructions,
            prompt: WindowDescriptionSearch.prompt(query: query, candidates: candidates),
            timeLimit: Self.describedSearchTimeLimit
        )
        guard !Task.isCancelled, let answer else { return }
        withAnimation(Motion.settle) {
            describedWindowIDs = WindowDescriptionSearch.ids(fromAnswer: answer, candidates: candidates)
        }
    }

    /// The model's matches as groups, in its order, each narrowed to the windows it named.
    func describedGroups(_ groups: [ApplicationGroup]) -> [ApplicationGroup] {
        guard !describedWindowIDs.isEmpty else { return [] }
        let rank = Dictionary(describedWindowIDs.enumerated().map { ($1, $0) }, uniquingKeysWith: min)
        return groups
            .compactMap { group -> (ApplicationGroup, Int)? in
                let windows = group.windows.filter { rank[$0.id] != nil }
                guard let best = windows.compactMap({ rank[$0.id] }).min() else { return nil }
                return (group.narrowing(to: windows), best)
            }
            .sorted { $0.1 < $1.1 }
            .map(\.0)
    }
}
