package pl.dmq.peering.session.controller

import pl.dmq.peering.session.screen.VideoCounters

/** What the current link's picture has delivered, or null between links. */
val SessionController.videoCounters: VideoCounters? get() = link?.videoCounters
