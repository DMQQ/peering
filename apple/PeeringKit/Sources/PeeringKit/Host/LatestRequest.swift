/// One live request per key, and the newest wins: beginning a request makes every older one for the same key stale, so its work can be stopped and its answer is never delivered.
public struct LatestRequest<Key: Hashable & Sendable>: Sendable {
    public typealias Token = UInt64

    private var newest: [Key: Token] = [:]
    private var issued: Token = 0

    public init() {}

    public mutating func begin(for key: Key) -> Token {
        issued += 1
        newest[key] = issued
        return issued
    }

    public func isNewest(_ token: Token, for key: Key) -> Bool {
        newest[key] == token
    }

    /// Whether this request's answer may be delivered. It may be once, and the key is then forgotten.
    public mutating func finish(_ token: Token, for key: Key) -> Bool {
        guard newest[key] == token else { return false }
        newest[key] = nil
        return true
    }

    /// Whoever asked is gone, so what is still running for the key is stale.
    public mutating func cancel(for key: Key) {
        newest[key] = nil
    }
}
