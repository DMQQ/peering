//! The QUIC listener: each established connection is admitted, then served with the phone's certificate key, exactly as a TLS
//! connection is. The handshake has already shown who the phone is.

use std::sync::Arc;

use peering_core::session::deps::is_pinned_key;
use peering_net::quic::QuicHostListener;

use peering_wire::direct_candidates::DirectCandidates;

use super::connection::serve_linked;
use super::pre_auth::{PreAuthGate, MAXIMUM_PRE_AUTH_CONNECTIONS};
use super::shared::Shared;
use super::{HostProfile, PeerInfo};

/// Where on this PC's networks a phone could reach it: private and Tailscale IPv4 addresses, asked for each time since
/// adapters come and go.
pub type LanAddresses = Arc<dyn Fn() -> Vec<std::net::Ipv4Addr> + Send + Sync>;

pub async fn serve_quic_listener(shared: Shared, profile: Arc<HostProfile>, mut listener: QuicHostListener, lan_addresses: LanAddresses) {
    let port = listener.local_addr().port();
    let gate = PreAuthGate::new(MAXIMUM_PRE_AUTH_CONNECTIONS);
    while let Some(accepted) = listener.accept().await {
        // A host that is switched off refuses the connection by dropping it, which closes it.
        if !shared.lock().hosting {
            continue;
        }
        let pins = shared.lock().pins.clone();
        let pinned = accepted.client_public_key.as_ref().is_some_and(|key| is_pinned_key(pins.as_ref(), key));
        let permit = match (pinned, accepted.relay.is_some()) {
            (true, _) => Some(gate.enter_pinned()),
            (false, true) => gate.enter_relayed(),
            (false, false) => gate.enter_from(accepted.address),
        };
        let Some(permit) = permit else { continue };
        let peer = PeerInfo {
            public_key: accepted.client_public_key,
            address: accepted.relay.is_none().then_some(accepted.address),
            via_relay: accepted.relay.is_some(),
            video_token: None,
            video_endpoint: None,
        };
        // A session on the relay sees this PC at the router's public address, which a phone behind the same router usually cannot
        // loop back to: these are the way back to the LAN.
        let candidates = lan_addresses().iter().map(|address| format!("{address}:{port}")).collect();
        let announcement = DirectCandidates::frame(candidates).into_iter().collect();
        tokio::task::spawn_local(serve_linked(shared.clone(), profile.clone(), accepted.stream, peer, Some(permit), Some(accepted.link), announcement));
    }
}
