use super::*;
use crate::vectors_dir::load;

fn bytes(hex_text: &str) -> Vec<u8> {
    hex::decode(hex_text).unwrap()
}

#[test]
fn knows_every_kind_the_iphone_sends_over_quic() {
    for (byte, kind) in [
        (0x25, MessageKind::DirectCommand),
        (0x26, MessageKind::DirectCandidates),
        (0x27, MessageKind::ControlPipe),
        (0x28, MessageKind::Stream),
        (0x29, MessageKind::Goodbye),
        (0x2A, MessageKind::FrontmostApp),
        (0x2B, MessageKind::PathPing),
        (0x2C, MessageKind::PathPong),
        (0x2D, MessageKind::Wallpaper),
        (0x2E, MessageKind::FileOffer),
        (0x2F, MessageKind::HostSettings),
        (0x30, MessageKind::Unpair),
    ] {
        assert_eq!(MessageKind::from_byte(byte), Some(kind));
        assert_eq!(kind as u8, byte);
    }
    assert_eq!(MessageKind::from_byte(0x31), None);
}

#[test]
fn encodes_the_vector_frames() {
    for case in load("wire.json")["frames"].as_array().unwrap() {
        let kind = MessageKind::from_byte(case["kind"].as_u64().unwrap() as u8).unwrap();
        let payload = bytes(case["payload"].as_str().unwrap());
        assert_eq!(hex::encode(encode(kind, &payload)), case["bytes"].as_str().unwrap());
    }
}

#[test]
fn delivers_frames_split_and_coalesced_across_reads() {
    let vector = &load("wire.json")["decoderSplit"];
    let mut decoder = FrameDecoder::new();
    let feeds = vector["feeds"].as_array().unwrap();
    let expected = vector["framesAfterEachFeed"].as_array().unwrap();
    for (feed, want) in feeds.iter().zip(expected) {
        decoder.push(&bytes(feed.as_str().unwrap()));
        let mut got = Vec::new();
        while let Some(frame) = decoder.next_frame().unwrap() {
            got.push((frame.kind as u8, hex::encode(frame.payload)));
        }
        let want: Vec<(u8, String)> = want
            .as_array()
            .unwrap()
            .iter()
            .map(|f| (f["kind"].as_u64().unwrap() as u8, f["payload"].as_str().unwrap().to_string()))
            .collect();
        assert_eq!(got, want);
    }
}

#[test]
fn rejects_the_vector_errors_before_buffering_a_payload() {
    for case in load("wire.json")["decoderErrors"].as_array().unwrap() {
        let mut decoder = FrameDecoder::new();
        decoder.push(&bytes(case["bytes"].as_str().unwrap()));
        let error = decoder.next_frame().unwrap_err();
        let name = match error {
            FramingError::ZeroLength => "zeroLength",
            FramingError::FrameTooLarge { .. } => "tooLarge",
            FramingError::UnknownKind(_) => "unknownKind",
        };
        assert_eq!(name, case["error"].as_str().unwrap(), "{}", case["name"]);
    }
}

#[test]
fn a_frame_declared_past_the_limit_is_refused_before_it_is_buffered() {
    let mut decoder = FrameDecoder::with_limit(UNPROVEN_PEER_FRAME_LIMIT);
    decoder.push(&(UNPROVEN_PEER_FRAME_LIMIT + 1).to_be_bytes());
    assert_eq!(decoder.next_frame(), Err(FramingError::FrameTooLarge { declared: UNPROVEN_PEER_FRAME_LIMIT + 1 }));
}

#[test]
fn a_frame_at_the_limit_is_read_and_lifting_the_limit_admits_a_larger_one() {
    let mut decoder = FrameDecoder::with_limit(UNPROVEN_PEER_FRAME_LIMIT);
    decoder.push(&encode(MessageKind::Command, &vec![1; UNPROVEN_PEER_FRAME_LIMIT as usize - 1]));
    assert_eq!(decoder.next_frame().unwrap().unwrap().payload.len(), UNPROVEN_PEER_FRAME_LIMIT as usize - 1);

    decoder.push(&encode(MessageKind::Command, &vec![2; 200_000]));
    assert!(decoder.next_frame().is_err());
    decoder.set_limit(MAX_FRAME_LENGTH);
    assert_eq!(decoder.next_frame().unwrap().unwrap().payload.len(), 200_000);
}

#[test]
fn waits_for_the_rest_of_a_partial_frame() {
    let mut decoder = FrameDecoder::new();
    let whole = encode(MessageKind::Ping, b"{}");
    decoder.push(&whole[..whole.len() - 1]);
    assert_eq!(decoder.next_frame().unwrap(), None);
    decoder.push(&whole[whole.len() - 1..]);
    assert_eq!(decoder.next_frame().unwrap().unwrap().payload, b"{}");
    assert_eq!(decoder.buffered(), 0);
}

#[test]
fn an_activity_token_frame_decodes_rather_than_closing_the_connection() {
    let mut decoder = FrameDecoder::new();
    decoder.push(&encode(MessageKind::ActivityToken, b"{}"));
    assert_eq!(decoder.next_frame().unwrap().unwrap().kind, MessageKind::ActivityToken);
}

#[test]
fn every_kind_round_trips_through_its_byte() {
    for byte in 0..=255u8 {
        if let Some(kind) = MessageKind::from_byte(byte) {
            assert_eq!(kind as u8, byte);
        }
    }
}

/// A frame as a newer peer would put it on the wire, with a kind byte this build has no name for.
fn newer_frame(payload: &[u8]) -> Vec<u8> {
    let mut bytes = (payload.len() as u32 + 1).to_be_bytes().to_vec();
    bytes.push(0x7E);
    bytes.extend_from_slice(payload);
    bytes
}

fn drain_known(decoder: &mut FrameDecoder) -> Vec<Frame> {
    std::iter::from_fn(|| decoder.next_known_frame().unwrap()).collect()
}

#[test]
fn a_frame_of_an_unknown_kind_is_stepped_over_and_the_frames_either_side_are_delivered() {
    let before = Frame::new(MessageKind::Command, b"before".to_vec());
    let after = Frame::new(MessageKind::Ping, b"after".to_vec());
    let mut decoder = FrameDecoder::new();
    decoder.push(&[before.encode(), newer_frame(b"from a newer build"), newer_frame(b""), after.encode()].concat());

    assert_eq!(drain_known(&mut decoder), vec![before, after]);
    assert_eq!(decoder.buffered(), 0);
}

#[test]
fn a_frame_of_an_unknown_kind_is_stepped_over_when_it_arrives_in_pieces() {
    let after = Frame::new(MessageKind::Ping, b"after".to_vec());
    let bytes = [newer_frame(&[9; 300]), after.encode()].concat();
    let mut decoder = FrameDecoder::new();
    let mut got = Vec::new();
    for piece in bytes.chunks(7) {
        decoder.push(piece);
        got.extend(drain_known(&mut decoder));
    }

    assert_eq!(got, vec![after]);
    assert_eq!(decoder.buffered(), 0);
}

#[test]
fn a_frame_of_an_unknown_kind_is_still_held_to_the_frame_limit() {
    let mut decoder = FrameDecoder::with_limit(UNPROVEN_PEER_FRAME_LIMIT);
    decoder.push(&newer_frame(&vec![0; UNPROVEN_PEER_FRAME_LIMIT as usize])[..5]);
    assert_eq!(decoder.next_known_frame(), Err(FramingError::FrameTooLarge { declared: UNPROVEN_PEER_FRAME_LIMIT + 1 }));

    let mut whole = FrameDecoder::new();
    let mut header = (MAX_FRAME_LENGTH + 1).to_be_bytes().to_vec();
    header.push(0x7E);
    whole.push(&header);
    assert_eq!(whole.next_known_frame(), Err(FramingError::FrameTooLarge { declared: MAX_FRAME_LENGTH + 1 }));
}

#[test]
fn stepping_over_unknown_kinds_does_not_excuse_bytes_that_are_not_frames() {
    let mut decoder = FrameDecoder::new();
    decoder.push(&[newer_frame(b"x"), vec![0, 0, 0, 0]].concat());
    assert_eq!(decoder.next_known_frame(), Err(FramingError::ZeroLength));
}

#[test]
fn the_strict_read_still_refuses_a_frame_of_an_unknown_kind() {
    let mut decoder = FrameDecoder::new();
    decoder.push(&newer_frame(b"x"));
    assert_eq!(decoder.next_frame(), Err(FramingError::UnknownKind(0x7E)));
}
