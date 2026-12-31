
use peering_core::fakes::secret_store::InMemorySecretStore;
use peering_wire::framing::{Frame, FrameDecoder, MessageKind};
use tokio::io::{AsyncReadExt, AsyncWriteExt};

use super::testing::{FakeRelay, Phone, PATIENCE};
use super::*;


fn identity(name: &str) -> HostIdentity {
    HostIdentity::load(&InMemorySecretStore::default(), name).expect("an identity is made")
}

async fn listening() -> QuicHostListener {
    QuicHostListener::bind(&identity("host"), "127.0.0.1:0".parse().unwrap(), Limits::default()).await.unwrap()
}

async fn connected() -> (QuicHostListener, Phone, Accepted) {
    let mut listener = listening().await;
    let mut phone = Phone::dial(listener.local_addr()).await;
    let (accepted, ()) = tokio::join!(
        async { tokio::time::timeout(PATIENCE, listener.accept()).await.expect("a connection arrives").expect("the listener runs") },
        async {
            phone.run_until(|session, _| session.connection.is_established()).await;
        }
    );
    (listener, phone, accepted)
}

fn ping(text: &str) -> Frame {
    Frame::new(MessageKind::Ping, text.as_bytes().to_vec())
}

async fn read_frame(stream: &mut QuicStream) -> Frame {
    let mut decoder = FrameDecoder::new();
    let mut chunk = [0u8; 4096];
    loop {
        if let Some(frame) = decoder.next_frame().unwrap() {
            return frame;
        }
        let count = tokio::time::timeout(PATIENCE, stream.read(&mut chunk)).await.expect("bytes arrive").unwrap();
        assert!(count > 0, "the stream ended before a whole frame");
        decoder.push(&chunk[..count]);
    }
}

#[tokio::test(flavor = "current_thread")]
async fn an_accepted_connection_carries_the_phones_pin_and_address() {
    let (_listener, phone, accepted) = connected().await;
    assert_eq!(accepted.client_public_key.as_deref(), Some(phone.public_key.as_slice()));
    assert_eq!(accepted.client_public_key.as_ref().map(Vec::len), Some(65));
    assert!(accepted.address.is_loopback());
}

#[tokio::test(flavor = "current_thread")]
async fn a_frame_the_phone_sends_is_read_from_the_stream_as_encoded_bytes() {
    let (_listener, mut phone, mut accepted) = connected().await;
    phone.session.send(&ping("hello"));
    phone.flush();

    assert_eq!(read_frame(&mut accepted.stream).await, ping("hello"));
}

#[tokio::test(flavor = "current_thread")]
async fn framed_bytes_written_to_the_stream_reach_the_phone_as_frames() {
    let (_listener, mut phone, mut accepted) = connected().await;
    let mut bytes = ping("one").encode();
    bytes.extend(Frame::new(MessageKind::Command, b"{}".to_vec()).encode());
    // The second frame is cut in two, as a TLS writer's buffer might.
    let (head, tail) = bytes.split_at(bytes.len() - 1);
    accepted.stream.write_all(head).await.unwrap();
    accepted.stream.write_all(tail).await.unwrap();

    let frames = phone.run_until(|_, received| received.len() == 2).await;
    assert_eq!(frames, vec![ping("one"), Frame::new(MessageKind::Command, b"{}".to_vec())]);
}

#[tokio::test(flavor = "current_thread")]
async fn a_picture_written_to_the_stream_arrives_whole_as_datagrams() {
    let (_listener, mut phone, mut accepted) = connected().await;
    let picture = Frame::new(MessageKind::VideoFrame, (0..30_000u32).map(|n| (n % 253) as u8).collect());
    accepted.stream.write_all(&picture.encode()).await.unwrap();

    let frames = phone.run_until(|_, received| !received.is_empty()).await;
    assert_eq!(frames, vec![picture]);
}

#[tokio::test(flavor = "current_thread")]
async fn shutting_the_stream_down_closes_the_connection_for_the_phone() {
    let (_listener, mut phone, mut accepted) = connected().await;
    accepted.stream.write_all(&ping("last").encode()).await.unwrap();
    accepted.stream.shutdown().await.unwrap();

    let frames = phone.run_until(|session, _| session.connection.is_ended()).await;
    assert_eq!(frames, vec![ping("last")], "what was written before the close still arrives");
}

#[tokio::test(flavor = "current_thread")]
async fn the_phone_leaving_ends_the_stream_with_end_of_file() {
    let (_listener, mut phone, mut accepted) = connected().await;
    phone.session.send(&Frame::empty(MessageKind::Goodbye));
    phone.flush();
    phone.session.connection.close("leaving");
    phone.flush();

    assert_eq!(read_frame(&mut accepted.stream).await, Frame::empty(MessageKind::Goodbye));
    let mut rest = Vec::new();
    let read = tokio::time::timeout(PATIENCE, accepted.stream.read_to_end(&mut rest)).await.expect("the stream ends");
    assert!(read.is_ok());
    assert!(rest.is_empty());
}

#[tokio::test(flavor = "current_thread")]
async fn bytes_that_are_not_frames_are_refused_by_the_writer() {
    let (_listener, _phone, mut accepted) = connected().await;
    let error = accepted.stream.write_all(&[0, 0, 0, 0, 1]).await.unwrap_err();
    assert_eq!(error.kind(), std::io::ErrorKind::InvalidData);
}

#[tokio::test(flavor = "current_thread")]
async fn dropping_the_stream_closes_the_connection() {
    let (_listener, mut phone, accepted) = connected().await;
    drop(accepted);

    phone.run_until(|session, _| session.connection.is_ended()).await;
}

#[tokio::test(flavor = "current_thread")]
async fn a_second_phone_is_accepted_beside_the_first() {
    let (mut listener, _first, _stream) = connected().await;
    let mut second = Phone::dial(listener.local_addr()).await;
    let (accepted, ()) = tokio::join!(
        async { tokio::time::timeout(PATIENCE, listener.accept()).await.unwrap().unwrap() },
        async {
            second.run_until(|session, _| session.connection.is_established()).await;
        }
    );
    assert_eq!(accepted.client_public_key.as_deref(), Some(second.public_key.as_slice()));
}

const HOST_TOKEN: [u8; 16] = [0x11; 16];
const PHONE_TOKEN: [u8; 16] = [0x22; 16];

#[tokio::test(flavor = "current_thread")]
async fn a_phone_behind_a_relay_allocation_connects_and_is_told_which_route_it_used() {
    let mut listener = listening().await;
    let relay = FakeRelay::start(HOST_TOKEN, PHONE_TOKEN).await;
    let route = RelayRoute { address: relay.address, token: HOST_TOKEN };
    listener.attach_relay(route);
    let mut phone = Phone::dial_via_relay(relay.address, PHONE_TOKEN).await;

    let (accepted, ()) = tokio::join!(
        async { tokio::time::timeout(PATIENCE, listener.accept()).await.expect("a connection arrives").expect("the listener runs") },
        async {
            phone.run_until(|session, _| session.connection.is_established()).await;
        }
    );

    assert_eq!(accepted.relay, Some(route));
    assert_eq!(accepted.client_public_key.as_deref(), Some(phone.public_key.as_slice()));
}

#[tokio::test(flavor = "current_thread")]
async fn frames_cross_a_relayed_session_in_both_directions() {
    let mut listener = listening().await;
    let relay = FakeRelay::start(HOST_TOKEN, PHONE_TOKEN).await;
    listener.attach_relay(RelayRoute { address: relay.address, token: HOST_TOKEN });
    let mut phone = Phone::dial_via_relay(relay.address, PHONE_TOKEN).await;
    let (mut accepted, ()) = tokio::join!(
        async { tokio::time::timeout(PATIENCE, listener.accept()).await.unwrap().unwrap() },
        async {
            phone.run_until(|session, _| session.connection.is_established()).await;
        }
    );

    phone.session.send(&ping("up"));
    phone.flush();
    assert_eq!(read_frame(&mut accepted.stream).await, ping("up"));

    accepted.stream.write_all(&ping("down").encode()).await.unwrap();
    let frames = phone.run_until(|_, received| !received.is_empty()).await;
    assert_eq!(frames, vec![ping("down")]);
}

#[tokio::test(flavor = "current_thread")]
async fn a_lan_phone_is_not_marked_as_relayed() {
    let (_listener, _phone, accepted) = connected().await;
    assert_eq!(accepted.relay, None);
}

#[tokio::test(flavor = "current_thread")]
async fn the_link_reports_the_paths_measurements_once_there_has_been_traffic() {
    let (_listener, mut phone, mut accepted) = connected().await;
    accepted.stream.write_all(&Frame::new(MessageKind::VideoFrame, vec![5; 60_000]).encode()).await.unwrap();
    phone.run_until(|_, received| !received.is_empty()).await;

    let reading = tokio::time::timeout(PATIENCE, async {
        loop {
            if let Some(reading) = accepted.link.reading().filter(|reading| !reading.round_trip.is_zero()) {
                return reading;
            }
            tokio::task::yield_now().await;
        }
    })
    .await
    .expect("the driver publishes a reading");

    assert!(reading.minimum_round_trip <= reading.round_trip);
    assert!(reading.sent_bytes > 60_000, "the totals the repair data is set from");
    assert!(reading.path.is_some());
}

#[tokio::test(flavor = "current_thread")]
async fn a_parity_group_set_through_the_link_does_not_stop_pictures_arriving() {
    let (_listener, mut phone, mut accepted) = connected().await;
    accepted.link.set_parity_group(4);
    let picture = Frame::new(MessageKind::VideoFrame, (0..40_000u32).map(|n| (n % 249) as u8).collect());
    accepted.stream.write_all(&picture.encode()).await.unwrap();

    assert_eq!(phone.run_until(|_, received| !received.is_empty()).await, vec![picture]);
}
