import PeeringKit

extension SessionModel {
    /// A connecting or reconnecting screen is up, or a dial that raises one is under way: the screen follows the dial by a moment. What must not land on such a screen asks this.
    var isUnderConnectionCover: Bool {
        connectingCover.holdsKeyboard || isDialling || isBeingPutBack
    }
}
