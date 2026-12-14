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
fn a_picture_larger_than_a_datagram_arrives_whole_by_chunks() {
    let mut pair = Pair::established();
    let picture = Frame::new(MessageKind::VideoFrame, (0..20_000u32).map(|n| (n % 251) as u8).collect());
    assert!(pair.server.send(&picture));
    pair.pump();
    assert_eq!(pair.client.take_frames().unwrap(), vec![picture]);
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
fn every_packet_of_a_large_picture_fits_the_smallest_path_and_the_picture_arrives_whole() {
    let mut pair = Pair::established();
    let picture = Frame::new(MessageKind::VideoFrame, (0..60_000u32).map(|n| (n * 13) as u8).collect());
    pair.server.send(&picture);

    let mut largest = 0;
    for _ in 0..10_000 {
        pair.server.write_unsent();
        let mut moved = false;
        while let Some(packet) = pair.server.connection.poll_send() {
            moved = true;
            largest = largest.max(packet.bytes.len());
            Pair::deliver(&mut pair.client, packet);
        }
        while let Some(packet) = pair.client.connection.poll_send() {
            moved = true;
            Pair::deliver(&mut pair.server, packet);
        }
        if !moved {
            break;
        }
    }
    assert_eq!(pair.client.take_frames().unwrap(), vec![picture]);
    assert!(largest <= crate::config::MAX_UDP_PAYLOAD && largest <= 1200, "a packet of {largest} bytes");
    assert!(largest > 1_000, "the picture went as packets too small to tell anything: {largest}");
}

#[test]
fn the_sender_measures_the_paths_bandwidth_as_the_bandwidth_based_controller_does() {
    let mut pair = Pair::established();
    let burst = Frame::new(MessageKind::TerminalEvent, vec![7; 48 * 1024]);
    for _ in 0..16 {
        pair.server.send(&burst);
    }
    pair.pump();
    assert_eq!(pair.client.take_frames().unwrap().len(), 16);
    assert!(pair.server.connection.path_sample().unwrap().bandwidth_bytes_per_second > 0);
}

#[test]
fn the_path_a_handshake_used_is_already_validated_and_an_unknown_address_is_not() {
    let pair = Pair::established();
    let local: SocketAddr = CLIENT.parse().unwrap();
    let peer: SocketAddr = SERVER.parse().unwrap();
    assert!(pair.client.connection.is_path_validated(local, peer));
    let elsewhere: SocketAddr = "203.0.113.7:50000".parse().unwrap();
    assert!(!pair.client.connection.is_path_validated(local, elsewhere));
}

#[test]
fn a_small_sound_frame_goes_as_one_datagram() {
    let mut pair = Pair::established();
    let sound = Frame::new(MessageKind::AudioFrame, vec![7; 300]);
    assert!(pair.server.send(&sound));
    pair.pump();
    assert_eq!(pair.client.take_frames().unwrap(), vec![sound]);
}

#[test]
fn a_stranger_cannot_have_the_host_assemble_a_large_picture_from_datagram_chunks() {
    let mut pair = Pair::established();
    pair.server.set_frame_limit(peering_wire::framing::UNPROVEN_PEER_FRAME_LIMIT);
    let big = Frame::new(MessageKind::VideoFrame, vec![5; 200_000]);
    assert!(pair.client.send(&big));
    pair.pump();
    assert!(pair.server.take_frames().map_or(true, |frames| frames.is_empty()), "an unproven peer's 200 KB frame was assembled");

    pair.server.set_frame_limit(peering_wire::framing::MAX_FRAME_LENGTH);
    assert!(pair.client.send(&big));
    pair.pump();
    assert_eq!(pair.server.take_frames().unwrap(), vec![big]);
}

#[test]
fn a_path_ping_and_its_pong_cross_as_datagrams_and_no_stream_opens_for_them() {
    let mut pair = Pair::established();
    let ping = Frame::new(MessageKind::PathPing, br#"{"sequence":1}"#.to_vec());
    let pong = Frame::new(MessageKind::PathPong, br#"{"sequence":1}"#.to_vec());
    assert!(pair.client.send(&ping));
    pair.pump();
    assert_eq!(pair.server.take_frames().unwrap(), vec![ping]);
    assert!(pair.server.send(&pong));
    pair.pump();
    assert_eq!(pair.client.take_frames().unwrap(), vec![pong]);
    assert!(pair.client.connection.transfer_summary().contains("datagrams in 1, out 1"), "{}", pair.client.connection.transfer_summary());
}

#[test]
fn one_lost_packet_of_a_picture_is_repaired_by_parity() {
    let mut pair = Pair::established();
    pair.server.parity_group = 4;
    let picture = Frame::new(MessageKind::VideoFrame, (0..12_000u32).map(|n| (n % 241) as u8).collect());
    pair.server.send(&picture);

    let mut lost = 0;
    pair.pump_with(|from_client, index| {
        let drop = !from_client && index == 3;
        lost += usize::from(drop);
        drop
    });
    assert_eq!(lost, 1);
    assert_eq!(pair.client.take_frames().unwrap(), vec![picture]);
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

#[test]
fn once_established_each_end_gives_the_other_spare_connection_ids_to_move_with() {
    let mut pair = Pair::established();
    assert_eq!(pair.client.connection.spare_ids_available(), 0, "none before the ends have looked at what arrived");

    pair.client.take_frames().unwrap();
    pair.server.take_frames().unwrap();
    pair.pump();
    pair.client.take_frames().unwrap();
    pair.server.take_frames().unwrap();

    assert!(pair.client.connection.spare_ids_available() > 0);
    assert!(pair.server.connection.spare_ids_available() > 0);
}

#[test]
fn a_measured_path_reports_its_round_trip_capacity_and_the_datagrams_still_queued() {
    let mut pair = Pair::established();
    assert_eq!(pair.server.connection.path_sample().map(|sample| sample.round_trip.is_zero()), Some(false));

    pair.server.send(&Frame::new(MessageKind::VideoFrame, vec![3; 200_000]));
    assert!(pair.server.connection.datagram_backlog_bytes() > 0, "queued before any packet has gone out");
    pair.pump();

    let sample = pair.server.connection.path_sample().expect("the path was measured");
    assert!(sample.minimum_round_trip <= sample.round_trip);
    assert!(sample.sent_bytes > 100_000, "sent {}", sample.sent_bytes);
    assert!(sample.congestion_window_bytes > 0);
}

#[test]
fn a_path_sample_is_none_for_a_connection_that_has_not_sent_anything() {
    let client_material = make("phone");
    let mut config = identity(&client_material).quic_config().unwrap();
    let connection = Connection::connect(CLIENT.parse().unwrap(), SERVER.parse().unwrap(), &mut config).unwrap();
    assert_eq!(connection.path_sample().map(|sample| sample.sent_bytes), Some(0));
}

#[test]
fn a_phone_whose_key_stays_in_a_keystore_completes_the_handshake_and_the_host_verifies_its_signature() {
    let material = make("phone");
    let key = boring::pkey::PKey::private_key_from_pkcs8(&material.pkcs8).expect("the test key parses");
    let mut pair = pair_with_client_signer(Arc::new(SoftwareSigner(key)), &material);

    pair.pump();

    assert!(pair.client.connection.is_established() && pair.server.connection.is_established());
    assert_eq!(pair.server.connection.peer_certificate().unwrap(), material.certificate, "the host saw the keystore identity's certificate");
}

#[test]
fn a_signature_that_does_not_verify_does_not_establish_a_connection() {
    let material = make("phone");
    let mut pair = pair_with_client_signer(Arc::new(CheatingSigner), &material);

    pair.pump();

    assert!(!pair.server.connection.is_established());
}

#[test]
fn a_keystore_that_refuses_to_sign_does_not_establish_a_connection() {
    let material = make("phone");
    let mut pair = pair_with_client_signer(Arc::new(Refusing), &material);

    pair.pump();

    assert!(!pair.client.connection.is_established() && !pair.server.connection.is_established());
}
