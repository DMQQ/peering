import RemoteCore
import SwiftUI

extension View {
    /// Offers the Unlock sheet when the session's Mac reports its lock screen, once per lock.
    func macUnlockSheet() -> some View {
        modifier(MacUnlockSheetPresenter())
    }
}

private struct MacUnlockSheetPresenter: ViewModifier {
    @Environment(SessionModel.self) private var model
    private let coordinator = MacUnlockCoordinator.shared

    func body(content: Content) -> some View {
        content
            .onChange(of: model.remoteNotice, initial: true) { observe() }
            .onChange(of: model.phase) { observe() }
            .sheet(isPresented: Binding(
                get: { coordinator.presentedHostID != nil && coordinator.presentedHostID == model.currentHostID },
                set: { if !$0 { coordinator.dismiss() } }
            )) {
                if let hostID = model.currentHostID {
                    MacUnlockSheet(hostID: hostID, purpose: coordinator.presentedPurpose)
                        .formSheetBackground()
                }
            }
    }

    private func observe() {
        guard model.phase == .ready, let hostID = model.currentHostID else { return }
        coordinator.observe(model.remoteNotice, hostID: hostID)
    }
}
