//! The task that owns the UDP sockets and the listener: it moves packets, runs timers and turns the listener's events into
//! streams for the host to serve.

use std::collections::HashMap;
use std::net::{SocketAddr, UdpSocket as StdUdpSocket};
use std::sync::Arc;
use std::time::{Duration, Instant};

use peering_core::ports::link::LinkReading;
use peering_quic::listener::{ConnectionKey, Event, Listener, PortId, RelayRoute, Transmit};
use tokio::net::UdpSocket;
use tokio::sync::mpsc;
use tokio::task::JoinHandle;

use super::stream::{Command, Flow, QuicLink, QuicStream};
use super::Accepted;
use crate::tls::public_key_of_certificate;

const DATAGRAM_BUFFER: usize = 2048;
/// Without a timer quiche wants, wake at least this often to let handshake deadlines and idle limits be checked.
const LONGEST_WAIT: Duration = Duration::from_secs(1);

struct Link {
    incoming: mpsc::UnboundedSender<Vec<u8>>,
    flow: Arc<Flow>,
}

/// A relay allocation's own socket, and the task that reads it.
struct RelayPort {
    sender: Sender,
    reader: JoinHandle<()>,
}

/// Sends on a socket without waiting for tokio to report it writable. `try_send_to` only tries once the reactor has seen the
/// socket ready, so on a socket nobody has polled yet (a new relay port) the first datagram, the bind, was silently dropped.
/// A datagram the OS will not take now is dropped, as the network might: QUIC resends what matters.
#[derive(Clone)]
pub(super) struct Sender(Arc<StdUdpSocket>);

impl Sender {
    fn send(&self, bytes: &[u8], to: SocketAddr) {
        let _ = self.0.send_to(bytes, to);
    }
}

/// A non-blocking socket bound to `address`, split into the half tokio reads and the half that sends.
pub(super) fn open_socket(address: SocketAddr) -> std::io::Result<(UdpSocket, Sender)> {
    let socket = StdUdpSocket::bind(address)?;
    socket.set_nonblocking(true)?;
    let sender = Sender(Arc::new(socket.try_clone()?));
    Ok((UdpSocket::from_std(socket)?, sender))
}

/// A datagram a relay port's socket received.
struct Inbound {
    port: PortId,
    from: SocketAddr,
    bytes: Vec<u8>,
}

pub(super) async fn run(
    socket: UdpSocket,
    sender: Sender,
    listener: Listener,
    accepted: mpsc::UnboundedSender<Accepted>,
    commands_tx: mpsc::UnboundedSender<Command>,
    commands: mpsc::UnboundedReceiver<Command>,
) {
    let (inbound_tx, inbound) = mpsc::unbounded_channel();
    let mut driver = Driver { socket, sender, listener, accepted, commands_tx, links: HashMap::new(), ports: HashMap::new(), inbound_tx };
    driver.serve(commands, inbound).await;
}

struct Driver {
    socket: UdpSocket,
    sender: Sender,
    listener: Listener,
    accepted: mpsc::UnboundedSender<Accepted>,
    commands_tx: mpsc::UnboundedSender<Command>,
    links: HashMap<ConnectionKey, Link>,
    ports: HashMap<PortId, RelayPort>,
    inbound_tx: mpsc::UnboundedSender<Inbound>,
}

impl Driver {
    async fn serve(&mut self, mut commands: mpsc::UnboundedReceiver<Command>, mut inbound: mpsc::UnboundedReceiver<Inbound>) {
        let mut buffer = vec![0u8; DATAGRAM_BUFFER];
        loop {
            let wait = self.listener.next_timeout(Instant::now()).map_or(LONGEST_WAIT, |wait| wait.min(LONGEST_WAIT));
            tokio::select! {
                received = self.socket.recv_from(&mut buffer) => {
                    if let Ok((length, from)) = received {
                        self.listener.receive(&mut buffer[..length], from, None, Instant::now());
                    }
                    // Whatever else is already waiting is read before the packets are answered.
                    while let Ok((length, from)) = self.socket.try_recv_from(&mut buffer) {
                        self.listener.receive(&mut buffer[..length], from, None, Instant::now());
                    }
                }
                Some(mut datagram) = inbound.recv() => {
                    self.listener.receive(&mut datagram.bytes, datagram.from, Some(datagram.port), Instant::now());
                }
                Some(command) = commands.recv() => self.apply(command),
                () = tokio::time::sleep(wait) => self.listener.handle_timeout(Instant::now()),
            }
            self.pump();
        }
    }

    fn apply(&mut self, command: Command) {
        match command {
            Command::Attach(key) => self.listener.attach(key),
            Command::Send(key, frame) => {
                self.listener.send(key, &frame);
            }
            // What is already queued goes out first: once a close is queued quiche emits only that.
            Command::Close(key) => {
                self.transmit();
                self.listener.close(key, "closed");
            }
            Command::CloseAll(sent) => {
                self.transmit();
                self.listener.close_all("listener stopped");
                self.transmit();
                // Nobody waiting any more is a quit that ran out of time.
                let _ = sent.send(());
            }
            Command::AttachRelay(route) => self.attach_relay(route),
            Command::SetParity(key, group) => self.listener.set_parity_group(key, group),
            Command::LiftFrameLimit(key) => self.listener.lift_frame_limit(key),
        }
    }

    /// One socket per allocation, so the relay sees this end at an address of its own. A socket that cannot be opened leaves
    /// the allocation unused; the phone's attempt through it times out like any other unreachable route.
    fn attach_relay(&mut self, route: RelayRoute) {
        let Ok((socket, sender)) = open_socket(unspecified_like(route.address)) else { return };
        let port = self.listener.attach_relay(route, Instant::now());
        let reader = tokio::spawn(read_port(port, socket, self.inbound_tx.clone()));
        self.ports.insert(port, RelayPort { sender, reader });
    }

    /// Reacts to what the listener reported, sends what it wants sent, and tells writers how much the path has not taken.
    fn pump(&mut self) {
        self.dispatch_events();
        self.transmit();
        self.dispatch_events();
        for (key, link) in &self.links {
            link.flow.set_unsent(self.listener.unsent_bytes(*key));
            link.flow.set_reading(self.reading_of(*key));
        }
    }

    fn reading_of(&self, key: ConnectionKey) -> Option<LinkReading> {
        let sample = self.listener.path_sample(key)?;
        Some(LinkReading {
            backlog_bytes: self.listener.datagram_backlog_bytes(key),
            delivery_rate_bytes_per_second: sample.delivery_rate_bytes_per_second,
            bandwidth_bytes_per_second: sample.bandwidth_bytes_per_second,
            round_trip: sample.round_trip,
            minimum_round_trip: sample.minimum_round_trip,
            peer: self.listener.direct_peer_address(key),
            path: Some(sample.peer),
            sent_bytes: sample.sent_bytes,
            lost_bytes: sample.lost_bytes,
        })
    }

    fn dispatch_events(&mut self) {
        for event in self.listener.drain_events() {
            match event {
                Event::Opened { .. } | Event::RelayAdopted { .. } => {}
                Event::Established { key, peer_certificate, relay } => self.hand_out(key, peer_certificate, relay),
                Event::Frames { key, frames } => {
                    if let Some(link) = self.links.get(&key) {
                        for frame in frames {
                            let _ = link.incoming.send(frame.encode());
                        }
                    }
                }
                Event::Closed { key, .. } => {
                    self.links.remove(&key);
                }
                Event::PortClosed { port } => {
                    if let Some(closed) = self.ports.remove(&port) {
                        closed.reader.abort();
                    }
                }
            }
        }
    }

    fn hand_out(&mut self, key: ConnectionKey, peer_certificate: Option<Vec<u8>>, relay: Option<RelayRoute>) {
        let (incoming_tx, incoming) = mpsc::unbounded_channel();
        let flow = Arc::new(Flow::default());
        let stream = QuicStream::new(key, incoming, self.commands_tx.clone(), flow.clone());
        let link = Arc::new(QuicLink { key, flow: flow.clone(), commands: self.commands_tx.clone() });
        self.links.insert(key, Link { incoming: incoming_tx, flow });
        let Some(address) = self.listener.peer_address(key) else { return };
        let client_public_key = peer_certificate.as_deref().and_then(public_key_of_certificate);
        let _ = self.accepted.send(Accepted { stream, link, client_public_key, address, relay });
    }

    fn transmit(&mut self) {
        while let Some(Transmit { via, to, bytes, .. }) = self.listener.poll_transmit() {
            match via {
                Some(port) => {
                    if let Some(port) = self.ports.get(&port) {
                        port.sender.send(&bytes, to);
                    }
                }
                None => self.sender.send(&bytes, to),
            }
        }
    }
}

fn unspecified_like(relay: SocketAddr) -> SocketAddr {
    if relay.is_ipv4() { ([0, 0, 0, 0], 0).into() } else { ([0u16; 8], 0).into() }
}

async fn read_port(port: PortId, socket: UdpSocket, inbound: mpsc::UnboundedSender<Inbound>) {
    let mut buffer = vec![0u8; DATAGRAM_BUFFER];
    while let Ok((length, from)) = socket.recv_from(&mut buffer).await {
        if inbound.send(Inbound { port, from, bytes: buffer[..length].to_vec() }).is_err() {
            return;
        }
    }
}
