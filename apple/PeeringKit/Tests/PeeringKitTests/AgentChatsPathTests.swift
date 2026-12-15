import Testing

@testable import PeeringKit

struct AgentChatsPathTests {
    private func insert(_ proposed: [String], from current: [String], chats: Int) -> [String] {
        AgentChatsPath.insertingGrid(into: proposed, from: current, grid: "grid", isChat: { $0.hasPrefix("chat") }, openChats: chats)
    }

    @Test func slipsTheGridUnderAChatPushedWithSeveralOpen() {
        #expect(insert(["hub", "chat1"], from: ["hub"], chats: 2) == ["hub", "grid", "chat1"])
    }

    @Test func leavesALoneChatAlone() {
        #expect(insert(["hub", "chat1"], from: ["hub"], chats: 1) == ["hub", "chat1"])
    }

    @Test func doesNotAddASecondGrid() {
        #expect(insert(["hub", "grid", "chat2"], from: ["hub", "grid"], chats: 3) == ["hub", "grid", "chat2"])
    }

    @Test func ignoresPopsAndOtherPages() {
        #expect(insert(["hub"], from: ["hub", "chat1"], chats: 2) == ["hub"])
        #expect(insert(["hub", "files"], from: ["hub"], chats: 2) == ["hub", "files"])
    }
}
