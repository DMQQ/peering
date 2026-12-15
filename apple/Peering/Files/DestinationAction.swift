/// The one action a destination-choosing sheet offers once a folder is picked, such as sending shared files there.
struct DestinationAction {
    let title: String
    let isAvailable: Bool
    let perform: () -> Void
}
