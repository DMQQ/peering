/// Whether the Agents page says "No chats yet". Not over conversations found on the Mac: shown between an active chat
/// and its history, the sentence read as wrong.
public enum AgentsEmptyState {
    public static func shows(phoneChatCount: Int, macConversationCount: Int) -> Bool {
        phoneChatCount == 0 && macConversationCount == 0
    }
}
