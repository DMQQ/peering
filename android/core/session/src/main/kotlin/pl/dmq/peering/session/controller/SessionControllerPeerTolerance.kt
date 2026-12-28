package pl.dmq.peering.session.controller

/**
 * Whether the host steps over a frame kind, a message case or an enum value it has no name for. False until its hello
 * says so: a host from before the field ends the session on one, so such a thing still needs a capability flag for it.
 */
val SessionController.peerSkipsUnknownMessages: Boolean get() = link?.hello?.skipsUnknownMessages == true
