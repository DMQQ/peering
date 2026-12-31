//! A phone's end of a QUIC connection over a real UDP socket, for tests of the host. Enabled by the `testing` feature.

use std::net::SocketAddr;
use std::time::Duration;

use peering_core::fakes::secret_store::InMemorySecretStore;
use peering_quic::config::Identity;
use peering_quic::connection::Connection;
use peering_quic::session::Session;
use peering_wire::framing::Frame;
use tokio::net::UdpSocket;

use crate::identity::HostIdentity;

pub const PATIENCE: Duration = Duration::from_secs(5);

pub struct Phone {
    socket: UdpSocket,
    pub session: Session,
    host: SocketAddr,
    /// Set for a phone behind a relay: the token the relay forwards by, put in front of every packet sent to it.
    relay_token: Option<[u8; 16]>,
    pub public_key: Vec<u8>,
}

impl Phone {
    pub async fn dial(host: SocketAddr) -> Self {
        Self::dial_with(host, &phone_identity()).await
    }

    /// Dials as the phone that owns `identity`, for a test whose host has already paired with it.
    pub async fn dial_with(host: SocketAddr, identity: &HostIdentity) -> Self {
        let quic = Identity::from_pkcs8(identity.certificate_der(), identity.private_key_pkcs8()).unwrap();
        let socket = UdpSocket::bind("127.0.0.1:0").await.unwrap();
        let mut config = quic.quic_config().unwrap();
        let connection = Connection::connect(socket.local_addr().unwrap(), host, &mut config).unwrap();
        // `try_send_to` only tries once the reactor has seen the socket writable; without this the first flight can be dropped.
        socket.writable().await.expect("the socket becomes writable");
        let mut phone = Self { socket, session: Session::new(connection), host, public_key: identity.public_key_bytes(), relay_token: None };
        phone.flush();
        phone
    }

    /// Dials a host through a relay at `relay`: the phone's first datagram is its bare token, so the relay learns where it is.
    pub async fn dial_via_relay(relay: SocketAddr, token: [u8; 16]) -> Self {
        let mut phone = Self::dial(relay).await;
        phone.relay_token = Some(token);
        let _ = phone.socket.try_send_to(&token, relay);
        phone.flush();
        phone
    }

    /// The address the phone dialled.
    pub fn host(&self) -> SocketAddr {
        self.host
    }

    pub fn flush(&mut self) {
        self.session.write_unsent();
        while let Some(packet) = self.session.connection.poll_send() {
            match self.relay_token {
                Some(token) => {
                    let _ = self.socket.try_send_to(&[token.as_slice(), &packet.bytes].concat(), self.host);
                }
                None => {
                    let _ = self.socket.try_send_to(&packet.bytes, self.host);
                }
            }
        }
    }

    /// Runs the phone's end until `done` is satisfied, collecting the frames it receives.
    pub async fn run_until(&mut self, mut done: impl FnMut(&Session, &[Frame]) -> bool) -> Vec<Frame> {
        let mut received = Vec::new();
        let mut buffer = vec![0u8; 2048];
        let outcome = tokio::time::timeout(PATIENCE, async {
            loop {
                if let Ok(frames) = self.session.take_frames() {
                    received.extend(frames);
                }
                if done(&self.session, &received) {
                    return;
                }
                let wait = self.session.connection.timeout().unwrap_or(Duration::from_millis(50)).min(Duration::from_millis(50));
                tokio::select! {
                    Ok((length, from)) = self.socket.recv_from(&mut buffer) => {
                        let local = self.socket.local_addr().unwrap();
                        let _ = self.session.connection.receive(&mut buffer[..length], from, local);
                    }
                    () = tokio::time::sleep(wait) => self.session.connection.on_timeout(),
                }
                self.flush();
            }
        })
        .await;
        assert!(outcome.is_ok(), "the phone's end never reached the state the test waits for");
        received
    }
}


/// A fresh identity for a test phone.
pub fn phone_identity() -> HostIdentity {
    HostIdentity::load(&InMemorySecretStore::default(), "phone").expect("an identity is made")
}

/// A relay for one pair of ends: a datagram with a token in front goes to the other end's address with the token stripped. A
/// datagram that is only a token tells it where that end is.
pub struct FakeRelay {
    pub address: SocketAddr,
    task: tokio::task::JoinHandle<()>,
}

impl FakeRelay {
    pub async fn start(host_token: [u8; 16], phone_token: [u8; 16]) -> Self {
        let socket = UdpSocket::bind("127.0.0.1:0").await.expect("the relay binds");
        let address = socket.local_addr().expect("the relay has an address");
        let task = tokio::spawn(async move {
            let (mut host, mut phone): (Option<SocketAddr>, Option<SocketAddr>) = (None, None);
            let mut buffer = vec![0u8; 2048];
            while let Ok((length, from)) = socket.recv_from(&mut buffer).await {
                if length < 16 {
                    continue;
                }
                let token: [u8; 16] = buffer[..16].try_into().expect("sixteen bytes");
                let from_host = token == host_token;
                if from_host {
                    host = Some(from);
                } else if token == phone_token {
                    phone = Some(from);
                } else {
                    continue;
                }
                if length == 16 {
                    continue;
                }
                let target = if from_host { phone } else { host };
                if let Some(target) = target {
                    let _ = socket.send_to(&buffer[16..length], target).await;
                }
            }
        });
        Self { address, task }
    }
}

impl Drop for FakeRelay {
    fn drop(&mut self) {
        self.task.abort();
    }
}
