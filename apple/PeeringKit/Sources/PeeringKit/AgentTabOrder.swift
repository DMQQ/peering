import Foundation

/// The order a person has put their open chats in, applied over whatever order the Mac lists them in.
public enum AgentTabOrder {
    /// `ids` in the remembered order. Ones the memory has never seen keep their own order and follow the rest, so a new chat lands at the end.
    public static func applied(_ remembered: [UUID], to ids: [UUID]) -> [UUID] {
        let present = Set(ids)
        let known = remembered.filter(present.contains)
        let knownSet = Set(known)
        return known + ids.filter { !knownSet.contains($0) }
    }

    /// `moved` placed where `target` is: before it when dragged backwards, after it when dragged forwards, as a dropped card takes the place it lands on.
    public static func moving(_ moved: UUID, onto target: UUID, in ids: [UUID]) -> [UUID] {
        guard moved != target, let from = ids.firstIndex(of: moved), let to = ids.firstIndex(of: target) else { return ids }
        var result = ids
        result.remove(at: from)
        result.insert(moved, at: to)
        return result
    }
}
