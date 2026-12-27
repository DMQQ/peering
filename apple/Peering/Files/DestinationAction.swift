/// The one action a destination-choosing sheet offers once a folder is picked, such as sending shared files there.
struct DestinationAction {
    let title: String
    let isAvailable: Bool
    /// Handed the folder the sheet's own browser is on, so it acts where the person is looking and not where another browser was last left.
    let perform: (String) -> Void
}
