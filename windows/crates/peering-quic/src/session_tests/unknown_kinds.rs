use peering_wire::framing::{Frame, MessageKind};

use super::*;

/// A frame as a newer peer would put it on the wire, with a kind byte this build has no name for.
fn newer_frame(payload: &[u8]) -> Vec<u8> {
    let mut bytes = (payload.len() as u32 + 1).to_be_bytes().to_vec();
    bytes.push(0x7E);
    bytes.extend_from_slice(payload);
    bytes
}

/// Puts `bytes` on the stream `like` travels on, as they are.
fn send_raw(session: &mut Session, like: &Frame, bytes: &[u8]) {
    let stream = StreamClass::of(like).expect("a stream kind").stream_id(session.is_client);
    session.unsent.entry(stream).or_default().extend_from_slice(bytes);
    session.write_unsent_stream(stream);
}

#[test]
fn a_frame_of_an_unknown_kind_on_a_stream_is_stepped_over_and_the_frames_either_side_arrive() {
    let mut pair = Pair::established();
    let before = command("before");
    let after = command("after");

    assert!(pair.client.send(&before));
    send_raw(&mut pair.client, &before, &newer_frame(b"from a newer build"));
    assert!(pair.client.send(&after));
    pair.pump();

    assert_eq!(pair.server.take_frames().unwrap(), vec![before, after]);
    assert!(!pair.server.connection.is_ended());
}

#[test]
fn a_frame_of_an_unknown_kind_past_the_frame_limit_is_still_not_frames() {
    let mut pair = Pair::established();
    pair.server.set_frame_limit(64);

    send_raw(&mut pair.client, &command("x"), &newer_frame(&[0; 200]));
    pair.pump();

    assert_eq!(pair.server.take_frames(), Err(NotFrames(FramingError::FrameTooLarge { declared: 201 })));
}

#[test]
fn a_datagram_of_an_unknown_kind_is_dropped_and_the_next_one_arrives() {
    let mut pair = Pair::established();
    let sound = Frame::new(MessageKind::AudioFrame, vec![7; 40]);

    assert!(pair.server.connection.send_datagram(&newer_frame(b"new")));
    assert!(pair.server.send(&sound));
    pair.pump();

    assert_eq!(pair.client.take_frames().unwrap(), vec![sound]);
}
