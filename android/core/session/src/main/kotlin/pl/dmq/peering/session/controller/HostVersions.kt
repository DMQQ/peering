package pl.dmq.peering.session.controller

import pl.dmq.peering.wire.ServerHello

/** What the host's hello says about its own software, kept for a report from the field. */
data class HostVersions(val appVersion: String?, val appBuild: String?, val systemVersion: String?) {
    companion object {
        fun of(hello: ServerHello): HostVersions? =
            HostVersions(hello.hostAppVersion, hello.hostAppBuild, hello.hostSystemVersion)
                .takeIf { it.appVersion != null || it.appBuild != null || it.systemVersion != null }
    }
}
