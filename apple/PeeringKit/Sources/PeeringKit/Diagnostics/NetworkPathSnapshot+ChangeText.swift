extension NetworkPathSnapshot {
    /// What the network is now and what it was, for the one log line a change gets. Every interface is named: the one traffic prefers can stay "wifi" while cellular comes and goes beside it, which read as the same line printed over and over.
    public func changeText(from previous: NetworkPathSnapshot?) -> String {
        guard let previous else { return name }
        return "\(name), was \(previous.name)"
    }

    private var name: String {
        guard isSatisfied else { return "offline" }
        let names = [Interface.wired, .wifi, .cellular, .other].filter(interfaces.contains).map(\.rawValue)
        guard let last = names.last else { return "no interface named" }
        return names.count == 1 ? last : names.dropLast().joined(separator: ", ") + " and " + last
    }
}
