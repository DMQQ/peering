use std::net::SocketAddr;
use std::sync::Arc;

use peering_wire::framing::{Frame, MessageKind};

use super::*;
use crate::testing::{make, Material};
use crate::config::Identity;
use crate::connection::Packet;

const CLIENT: &str = "10.0.0.2:40000";
const SERVER: &str = "10.0.0.1:51515";

struct Pair {
    client: Session,
    server: Session,
    client_material: Material,
    server_material: Material,
}

fn identity(material: &Material) -> Identity {
    Identity::from_x963(&material.certificate, &material.x963).unwrap()
}

/// A key that signs as the Android Keystore does: the caller never sees it, only asks for signatures.
struct SoftwareSigner(boring::pkey::PKey<boring::pkey::Private>);

impl crate::config::Signer for SoftwareSigner {
    fn sign(&self, message: &[u8]) -> Option<Vec<u8>> {
        let mut signer = boring::sign::Signer::new(boring::hash::MessageDigest::sha256(), &self.0).ok()?;
        signer.update(message).ok()?;
        signer.sign_to_vec().ok()
    }
}

/// Signs wrongly on purpose, to see that a signature the host cannot verify is not accepted.
struct CheatingSigner;

impl crate::config::Signer for CheatingSigner {
    fn sign(&self, _message: &[u8]) -> Option<Vec<u8>> {
        Some(vec![0x30, 0x06, 0x02, 0x01, 0x01, 0x02, 0x01, 0x01])
    }
}

struct Refusing;

impl crate::config::Signer for Refusing {
    fn sign(&self, _message: &[u8]) -> Option<Vec<u8>> {
        None
    }
}

fn pair_with_client_signer(signer: Arc<dyn crate::config::Signer>, certificate: &Material) -> Pair {
    let server_material = make("host");
    let client_addr: SocketAddr = CLIENT.parse().unwrap();
    let server_addr: SocketAddr = SERVER.parse().unwrap();
    let mut client_config = Identity::with_signer(&certificate.certificate, signer).quic_config().unwrap();
    let mut server_config = identity(&server_material).quic_config().unwrap();
    let client = Connection::connect(client_addr, server_addr, &mut client_config).unwrap();
    let server = Connection::accept(crate::connection::random_connection_id().unwrap(), None, server_addr, client_addr, &mut server_config).unwrap();
    Pair { client: Session::new(client), server: Session::new(server), client_material: make("unused"), server_material }
}

impl Pair {
    fn new() -> Self {
        let client_material = make("phone");
        let server_material = make("host");
        let client_addr: SocketAddr = CLIENT.parse().unwrap();
        let server_addr: SocketAddr = SERVER.parse().unwrap();
        let mut client_config = identity(&client_material).quic_config().unwrap();
        let mut server_config = identity(&server_material).quic_config().unwrap();
        let client = Connection::connect(client_addr, server_addr, &mut client_config).unwrap();
        let server = Connection::accept(crate::connection::random_connection_id().unwrap(), None, server_addr, client_addr, &mut server_config).unwrap();
        Self { client: Session::new(client), server: Session::new(server), client_material, server_material }
    }

    fn established() -> Self {
        let mut pair = Self::new();
        pair.pump();
        assert!(pair.client.connection.is_established() && pair.server.connection.is_established());
        pair
    }

    fn deliver(session: &mut Session, mut packet: Packet) {
        let _ = session.connection.receive(&mut packet.bytes, packet.from, packet.to);
    }

    /// Moves packets both ways until neither end has any left, retrying held-back stream bytes between rounds.
    fn pump(&mut self) {
        self.pump_with(|_, _| false);
    }

    /// `drop(from_client, index)` says whether to lose the packet.
    fn pump_with(&mut self, mut drop: impl FnMut(bool, usize) -> bool) {
        let mut index = 0;
        for _ in 0..10_000 {
            self.client.write_unsent();
            self.server.write_unsent();
            let mut moved = false;
            while let Some(packet) = self.client.connection.poll_send() {
                moved = true;
                index += 1;
                if !drop(true, index) {
                    Self::deliver(&mut self.server, packet);
                }
            }
            while let Some(packet) = self.server.connection.poll_send() {
                moved = true;
                index += 1;
                if !drop(false, index) {
                    Self::deliver(&mut self.client, packet);
                }
            }
            if !moved {
                return;
            }
        }
        panic!("the connection never went quiet");
    }
}

fn command(text: &str) -> Frame {
    Frame::new(MessageKind::Command, text.as_bytes().to_vec())
}

#[test]
fn the_handshake_shows_each_end_the_others_certificate() {
    let pair = Pair::established();
    assert_eq!(pair.client.connection.peer_certificate().unwrap(), pair.server_material.certificate);
    assert_eq!(pair.server.connection.peer_certificate().unwrap(), pair.client_material.certificate);
}

#[test]
fn a_frame_on_every_stream_class_arrives_in_both_directions() {
    let mut pair = Pair::established();
    let frames = [
        Frame::new(MessageKind::ClientHello, b"hello".to_vec()),
        Frame::new(MessageKind::Ping, b"1".to_vec()),
        Frame::new(MessageKind::TerminalRequest, br#"{"input":{"id":1}}"#.to_vec()),
        Frame::new(MessageKind::AgentRequest, b"agent".to_vec()),
        Frame::new(MessageKind::TerminalRequest, br#"{"readFile":{"path":"a"}}"#.to_vec()),
    ];
    for frame in &frames {
        assert!(pair.client.send(frame));
        assert!(pair.server.send(frame));
    }
    pair.pump();

    let mut at_server = pair.server.take_frames().unwrap();
    let mut at_client = pair.client.take_frames().unwrap();
    for received in [&mut at_server, &mut at_client] {
        received.sort_by_key(|frame| frame.payload.clone());
        let mut expected = frames.to_vec();
        expected.sort_by_key(|frame| frame.payload.clone());
        assert_eq!(*received, expected);
    }
}

#[test]
fn frames_on_one_stream_arrive_in_order_even_when_split_across_packets() {
    let mut pair = Pair::established();
    let sent: Vec<Frame> = (0..200).map(|n| command(&format!("{n:0>2000}"))).collect();
    for frame in &sent {
        pair.client.send(frame);
    }
    pair.pump();
    assert_eq!(pair.server.take_frames().unwrap(), sent);
}

#[test]
fn a_command_overtakes_a_file_transfer_already_queued() {
    let mut pair = Pair::established();
    let chunk = format!(r#"{{"writeChunk":{{"data":"{}"}}}}"#, "x".repeat(16 * 1024)).into_bytes();
    for _ in 0..400 {
        pair.client.send(&Frame::new(MessageKind::TerminalRequest, chunk.clone()));
    }
    pair.client.send(&command("click"));
    assert!(pair.client.unsent_bytes() > 0, "the transfer is bigger than what quiche takes at once");

    let mut file_bytes_seen_when_command_arrived = None;
    let mut files_total = 0usize;
    for _ in 0..10_000 {
        pair.client.write_unsent();
        let mut moved = false;
        while let Some(packet) = pair.client.connection.poll_send() {
            moved = true;
            Pair::deliver(&mut pair.server, packet);
        }
        while let Some(packet) = pair.server.connection.poll_send() {
            moved = true;
            Pair::deliver(&mut pair.client, packet);
        }
        for frame in pair.server.take_frames().unwrap() {
            if frame.kind == MessageKind::Command {
                file_bytes_seen_when_command_arrived.get_or_insert(files_total);
            } else {
                files_total += 1;
            }
        }
        if !moved {
            break;
        }
    }
    let seen = file_bytes_seen_when_command_arrived.expect("the command arrived");
    assert!(seen < 400, "the command waited behind {seen} of 400 transfer chunks");
    assert_eq!(files_total, 400, "the whole transfer still arrived");
}

#[test]
fn a_clipboard_of_many_pieces_arrives_whole_in_both_directions() {
    let mut pair = Pair::established();
    let text: Vec<u8> = (0..70_000u32).map(|n| (n % 251) as u8).collect();
    let pieces = peering_wire::chunks::encode(MessageKind::ClipboardContent, &text, 9, peering_wire::chunks::CONTROL_CHUNK_SIZE);
    assert!(pieces.len() > 3);
    for piece in &pieces {
        assert!(pair.server.send(piece));
        assert!(pair.client.send(piece));
    }
    pair.pump();
    assert_eq!(pair.client.take_frames().unwrap(), pieces);
    assert_eq!(pair.server.take_frames().unwrap(), pieces);
}

#[test]
fn a_stream_description_overtakes_a_large_catalogue_already_queued() {
    let mut pair = Pair::established();
    let catalogue = Frame::new(MessageKind::Catalog, vec![0x43; 60_000]);
    for _ in 0..20 {
        pair.server.send(&catalogue);
    }
    let description = Frame::new(MessageKind::VideoConfig, b"{}".to_vec());
    pair.server.send(&description);

    let mut catalogues_before_it = 0;
    'moving: for _ in 0..10_000 {
        pair.server.write_unsent();
        while let Some(packet) = pair.server.connection.poll_send() {
            Pair::deliver(&mut pair.client, packet);
        }
        while let Some(packet) = pair.client.connection.poll_send() {
            Pair::deliver(&mut pair.server, packet);
        }
        for frame in pair.client.take_frames().unwrap() {
            if frame == description {
                break 'moving;
            }
            catalogues_before_it += 1;
        }
    }
    assert!(catalogues_before_it <= 1, "the description arrived after {catalogues_before_it} of 20 catalogue frames");
}

#[test]
fn a_goodbye_flushed_before_the_close_reaches_the_peer() {
    let mut pair = Pair::established();
    pair.client.send(&Frame::empty(MessageKind::Goodbye));
    // The packets carrying the frame go out first; quiche sends only the close once one is queued.
    while let Some(packet) = pair.client.connection.poll_send() {
        Pair::deliver(&mut pair.server, packet);
    }
    pair.client.connection.close("goodbye");
    pair.pump();

    let frames = pair.server.take_frames().unwrap();
    assert_eq!(frames, vec![Frame::empty(MessageKind::Goodbye)]);
    assert_eq!(pair.server.connection.close_reason().as_deref(), Some("goodbye"));
}

#[test]
fn a_frame_still_buffered_when_the_close_is_queued_is_lost() {
    let mut pair = Pair::established();
    pair.client.send(&Frame::empty(MessageKind::Goodbye));
    pair.client.connection.close("goodbye");
    pair.pump();

    assert_eq!(pair.server.take_frames().unwrap(), vec![]);
    assert_eq!(pair.server.connection.close_reason().as_deref(), Some("goodbye"));
}

#[test]
fn bytes_that_are_not_frames_end_the_session_with_an_error() {
    let mut pair = Pair::established();
    let stream = StreamClass::Control.stream_id(true);
    pair.client.connection.send_on_stream(stream, &[0xFF, 0xFF, 0xFF, 0xFF, 0x06]);
    pair.pump();
    assert!(pair.server.take_frames().is_err());
}

#[test]
fn a_stream_that_is_not_one_of_the_classes_is_ignored() {
    let mut pair = Pair::established();
    pair.client.connection.send_on_stream(StreamClass::Files.stream_id(true) + 4, b"stray");
    pair.pump();
    assert_eq!(pair.server.take_frames().unwrap(), vec![]);
}

#[path = "session_tests/datagrams.rs"]
mod datagrams;
#[path = "session_tests/paths.rs"]
mod paths;
#[path = "session_tests/keystore.rs"]
mod keystore;
#[path = "session_tests/unknown_kinds.rs"]
mod unknown_kinds;
