import CoreGraphics
import Foundation
import RemoteCore

extension HostModel {
    /// The window of a system password or Touch ID dialog, when the picture is an app or window and so cannot contain it. Nil without a listener: the window list is not read for nobody.
    var promptOutsidePictureWindow: WindowFacts? {
        guard !connectedClients.isEmpty, let source = capturingSource else { return nil }
        if case .display = source { return nil }
        return SystemPromptWindow.first(in: Self.onScreenWindows())
    }

    /// What that dialog says, for the phone's password sheet.
    func promptOutsidePictureText() async -> String? {
        guard let window = promptOutsidePictureWindow else { return nil }
        return await SystemPromptText.read(ownerPID: window.ownerPID)
    }

    /// The display holding the window's centre, else the main one.
    nonisolated static func display(containing window: WindowFacts) -> CGDirectDisplayID {
        var display: CGDirectDisplayID = 0
        var count: UInt32 = 0
        let point = CGPoint(x: window.centerX, y: window.centerY)
        guard CGGetDisplaysWithPoint(point, 1, &display, &count) == .success, count > 0 else { return CGMainDisplayID() }
        return display
    }

    private nonisolated static func onScreenWindows() -> [WindowFacts] {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else { return [] }
        return list.compactMap { info in
            guard let owner = info[kCGWindowOwnerName as String] as? String,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t,
                  let boundsDictionary = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDictionary)
            else { return nil }
            return WindowFacts(
                ownerName: owner, ownerPID: pid, width: bounds.width, height: bounds.height, centerX: bounds.midX, centerY: bounds.midY
            )
        }
    }
}
