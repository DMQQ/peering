package pl.dmq.peering.session.controller

/** How a connection that may be dialled again was lost. */
enum class LostLink {
    /** It stopped answering or its transport failed, which says nothing about why. */
    Silent,

    /** The host closed it. */
    ClosedByHost,

    /** It answered, but the picture was lost for good on it. */
    NoPicture,

    /** The phone gave it up for a better path. */
    LeftForAnotherPath,
}
