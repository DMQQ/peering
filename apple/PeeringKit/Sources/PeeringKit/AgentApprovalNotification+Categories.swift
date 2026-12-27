extension AgentApprovalNotification {
    /// The registered categories a publish from the app leaves in place beside its own: questions the notification
    /// extension gave buttons while the app was running, which the app's own list has never held.
    /// The app's definition stands under an identifier it owns, and `retired` are questions answered or replaced since.
    public static func categoriesLeftInPlace(registered: Set<String>, owned: Set<String>, retired: Set<String>) -> Set<String> {
        registered.filter { $0.hasPrefix(optionsCategoryPrefix) }.subtracting(owned).subtracting(retired)
    }
}
