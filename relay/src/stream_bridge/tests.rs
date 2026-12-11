use super::*;
use std::sync::Arc;

use tokio::net::TcpListener;

use crate::limits::PeerLimiter;
use crate::session::{Registry, CLIENT_SLOT, HOST_SLOT};
use crate::{tcp_relay, udp_relay};

const CLIENT_TOKEN: Token = [3u8; 16];
const HOST_TOKEN: Token = [4u8; 16];
const WAIT: Duration = Duration::from_secs(2);

/// A relay with the bridge on its control port, a session open, and the host bound over UDP.
async fn relay_with_host() -> (SocketAddr, UdpSocket, SocketAddr) {
    let registry = Arc::new(Registry::new(8));
    let routes = registry.routes();
    routes.open(&[CLIENT_TOKEN, HOST_TOKEN]);
    let video = udp_relay::serve((Ipv4Addr::LOCALHOST, 0).into(), Arc::clone(&routes), Duration::from_secs(300))
        .await
        .unwrap();
    let control = TcpListener::bind((Ipv4Addr::LOCALHOST, 0)).await.unwrap();
    let control_addr = control.local_addr().unwrap();
    tokio::spawn(tcp_relay::serve_bridged(
        control,
        registry,
        Duration::from_secs(30),
        Arc::new(PeerLimiter::default()),
        Some(forwarder_address(video)),
    ));
    let host = UdpSocket::bind((Ipv4Addr::LOCALHOST, 0)).await.unwrap();
    host.send_to(&[CLIENT_TOKEN, HOST_TOKEN][HOST_SLOT], video).await.unwrap();
    (control_addr, host, video)
}

async fn client(control: SocketAddr) -> TcpStream {
    let mut stream = TcpStream::connect(control).await.unwrap();
    stream.write_all(&[CLIENT_TOKEN, HOST_TOKEN][CLIENT_SLOT]).await.unwrap();
    stream
}

async fn send_frame(stream: &mut TcpStream, payload: &[u8]) {
    let mut frame = (payload.len() as u16).to_be_bytes().to_vec();
    frame.extend_from_slice(payload);
    stream.write_all(&frame).await.unwrap();
}

#[tokio::test]
async fn a_frame_from_the_end_reaches_the_peer_as_a_datagram() {
    let (control, host, _) = relay_with_host().await;
    let mut stream = client(control).await;

    send_frame(&mut stream, b"a quic packet").await;

    let mut buffer = [0u8; 1500];
    let (length, _) = timeout(WAIT, host.recv_from(&mut buffer)).await.unwrap().unwrap();
    assert_eq!(&buffer[..length], b"a quic packet");
}

#[tokio::test]
async fn a_datagram_from_the_peer_arrives_as_a_frame() {
    let (control, host, video) = relay_with_host().await;
    let mut stream = client(control).await;
    // An empty frame binds the end's slot, as a bare token does over UDP.
    send_frame(&mut stream, b"").await;
    tokio::time::sleep(Duration::from_millis(100)).await;

    let mut datagram = HOST_TOKEN.to_vec();
    datagram.extend_from_slice(b"the picture");
    host.send_to(&datagram, video).await.unwrap();

    let length = timeout(WAIT, stream.read_u16()).await.unwrap().unwrap() as usize;
    let mut payload = vec![0u8; length];
    stream.read_exact(&mut payload).await.unwrap();
    assert_eq!(payload, b"the picture");
}

#[tokio::test]
async fn an_unknown_token_is_closed_without_a_bridge() {
    let (control, _, _) = relay_with_host().await;
    let mut stream = TcpStream::connect(control).await.unwrap();
    stream.write_all(&[9u8; 16]).await.unwrap();

    let mut byte = [0u8; 1];
    let read = timeout(WAIT, stream.read(&mut byte)).await.unwrap();
    assert!(matches!(read, Ok(0) | Err(_)), "the relay closes a connection whose token it does not know");
}

#[test]
fn a_wildcard_forwarder_is_reached_on_loopback() {
    let v6: SocketAddr = "[::]:30190".parse().unwrap();
    let v4: SocketAddr = "0.0.0.0:30190".parse().unwrap();
    assert_eq!(forwarder_address(v6), "[::1]:30190".parse().unwrap());
    assert_eq!(forwarder_address(v4), "127.0.0.1:30190".parse().unwrap());
}
