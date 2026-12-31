//! The host's QUIC listener on tokio: one UDP socket, every established connection handed out as a byte stream that carries
//! encoded frames, so the session code above it is the same as over TLS.

use std::io;
use std::net::{IpAddr, SocketAddr};

use peering_quic::config::Identity;
use peering_quic::listener::{Limits, Listener, RelayRoute};
use tokio::sync::{mpsc, oneshot};
use tokio::task::JoinHandle;

use crate::identity::HostIdentity;

mod driver;
mod stream;
#[cfg(any(test, feature = "testing"))]
pub mod testing;

pub use stream::QuicStream;
use peering_core::ports::link::LinkControl;

/// A connection whose handshake is done.
pub struct Accepted {
    pub stream: QuicStream,
    /// The connection's measurements and parity, for the host to adapt the picture to the path.
    pub link: std::sync::Arc<dyn LinkControl>,
    /// The phone's pin value (65 byte point) from the certificate it presented; `None` when it presented none.
    pub client_public_key: Option<Vec<u8>>,
    /// Where the connection came from: the phone's address on the LAN, the relay's behind a relay.
    pub address: IpAddr,
    /// The relay allocation the connection arrived through, `None` on the LAN.
    pub relay: Option<RelayRoute>,
}

/// Attaches relay allocations to a listener that another task owns. Cheap to clone.
#[derive(Clone)]
pub struct QuicRelayAttacher(mpsc::UnboundedSender<stream::Command>);

impl QuicRelayAttacher {
    /// See [`QuicHostListener::attach_relay`].
    pub fn attach(&self, route: RelayRoute) {
        let _ = self.0.send(stream::Command::AttachRelay(route));
    }
}

/// Closes every connection of a listener that another task owns. Cheap to clone.
#[derive(Clone)]
pub struct QuicCloser(mpsc::UnboundedSender<stream::Command>);

impl QuicCloser {
    /// Tells every phone its connection is over and returns once those packets have left, so a phone dials again at once
    /// instead of waiting out the silence. Returns at once when the listener has already stopped.
    pub async fn close_all(&self) {
        let (sent, gone) = oneshot::channel();
        if self.0.send(stream::Command::CloseAll(sent)).is_ok() {
            // An error is the listener stopping first, which leaves nothing to wait for.
            let _ = gone.await;
        }
    }
}

pub struct QuicHostListener {
    accepted: mpsc::UnboundedReceiver<Accepted>,
    commands: mpsc::UnboundedSender<stream::Command>,
    local_addr: SocketAddr,
    task: JoinHandle<()>,
}

impl QuicHostListener {
    /// Binds `address` (UDP) and starts serving. Must be called inside a tokio runtime.
    pub async fn bind(identity: &HostIdentity, address: SocketAddr, limits: Limits) -> io::Result<Self> {
        let quic_identity = Identity::from_pkcs8(identity.certificate_der(), identity.private_key_pkcs8())
            .map_err(|error| io::Error::new(io::ErrorKind::InvalidInput, error))?;
        let (socket, sender) = driver::open_socket(address)?;
        let local_addr = socket.local_addr()?;
        let listener = Listener::new(&quic_identity, local_addr, limits).map_err(|error| io::Error::new(io::ErrorKind::InvalidInput, error))?;
        let (accepted_tx, accepted) = mpsc::unbounded_channel();
        let (commands, commands_rx) = mpsc::unbounded_channel();
        let task = tokio::spawn(driver::run(socket, sender, listener, accepted_tx, commands.clone(), commands_rx));
        Ok(Self { accepted, commands, local_addr, task })
    }

    pub fn local_addr(&self) -> SocketAddr {
        self.local_addr
    }

    /// Waits behind a relay allocation as well: a phone connecting through it opens a new session, and one whose session began
    /// on the LAN arrives on the connection it already has. The allocation is given up on its own when nobody uses it.
    pub fn attach_relay(&self, route: RelayRoute) {
        let _ = self.commands.send(stream::Command::AttachRelay(route));
    }

    pub fn relay_attacher(&self) -> QuicRelayAttacher {
        QuicRelayAttacher(self.commands.clone())
    }

    pub fn closer(&self) -> QuicCloser {
        QuicCloser(self.commands.clone())
    }

    /// The next connection to finish its handshake; `None` once the listener has stopped.
    pub async fn accept(&mut self) -> Option<Accepted> {
        self.accepted.recv().await
    }
}

impl Drop for QuicHostListener {
    fn drop(&mut self) {
        self.task.abort();
    }
}

#[cfg(test)]
mod tests;
