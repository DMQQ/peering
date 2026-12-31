//! A phone over a real QUIC connection to a host serving on a loopback port.

use peering_core::fakes::secret_store::InMemorySecretStore;
use peering_net::identity::HostIdentity;
use peering_net::quic::testing::{phone_identity, Phone};
use peering_net::quic::QuicHostListener;
use peering_quic::listener::Limits;
use peering_wire::framing::Frame;
use tokio::task::spawn_local;

use super::{harness_with_stored_secret, hello, role_frame, Harness, CLIENT_ID, CLIENT_NAME, CONTROL_ROLE};

pub const LOOPBACK: &str = "127.0.0.1:0";

/// Two private addresses the PC pretends to have, announced to a phone that is authorised.
pub fn lan_addresses() -> peering_host::runtime::LanAddresses {
    std::sync::Arc::new(|| vec!["192.168.1.20".parse().expect("an address"), "10.0.0.4".parse().expect("an address")])
}

pub fn hello_frames() -> [Frame; 2] {
    [role_frame(CONTROL_ROLE), hello()]
}

/// A host that already paired with the phone owning `phone`, serving QUIC on a loopback port, and that phone dialled in.
pub async fn paired_quic_phone() -> (Harness, Phone) {
    let phone = phone_identity();
    let list = format!(
        r#"[{{"id":"{CLIENT_ID}","name":"{CLIENT_NAME}","public_key":"{}","last_seen_unix":1}}]"#,
        hex::encode(phone.public_key_bytes())
    );
    let harness = harness_with_stored_secret("pairedDevices", list.as_bytes());
    let identity = HostIdentity::load(&InMemorySecretStore::default(), "Studio PC").expect("an identity is made");
    let listener = QuicHostListener::bind(&identity, LOOPBACK.parse().expect("an address"), Limits::default()).await.expect("the port binds");
    let host = listener.local_addr();
    harness.runtime.start_quitting(listener.closer());
    let runtime = harness.runtime.clone();
    spawn_local(async move { runtime.serve_quic(listener, lan_addresses()).await });
    let mut dialled = Phone::dial_with(host, &phone).await;
    dialled.run_until(|session, _| session.connection.is_established()).await;
    (harness, dialled)
}
