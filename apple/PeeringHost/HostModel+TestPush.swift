import Foundation

extension HostModel {
    func sendTestPush() {
        // registeredPushTokens, not allPushTokens: the latter omits connected phones, which are told over the session rather than pushed.
        let tokens = server?.registeredPushTokens() ?? []
        guard !tokens.isEmpty else {
            let message: LocalizedStringResource = "No device has registered a token with this Mac. Connect the phone once with this build installed."
            pushTestResult = message
            record(message, level: .warning)
            return
        }

        for token in tokens {
            relayRegistration?.notifyDevice(
                token: token,
                title: String(localized: "Terminal needs you"),
                body: String(localized: "A test notification from your Mac.")
            )
        }

        let connected = server?.connectedPushClientCount() ?? 0
        let message: LocalizedStringResource = connected > 0
            ? "Test sent. Devices with a token: \(tokens.count), connected now: \(connected)."
            : "Test sent. Devices with a token: \(tokens.count)."
        pushTestResult = message
        record(message)
    }
}
