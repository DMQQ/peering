//! One end's relay datagrams carried over TCP, for networks that block UDP to the relay.
//!
//! The end connects to the control port and presents its video token, exactly the sixteen bytes it
//! would put in front of a datagram. From then on each direction is a run of frames, a two byte
//! big-endian length and that many bytes of payload. The bridge feeds every frame into the relay's
//! own UDP forwarder from a loopback socket of its own, prefixed with the token, so routing, metering
//! and the other end are unchanged: to the forwarder this end is one more UDP address. An empty frame
//! from the end is a bare token, the bind and keepalive it would otherwise send over UDP.
//!
//! The payload is a QUIC packet the relay cannot read, as on the UDP path.

use std::net::{IpAddr, Ipv4Addr, Ipv6Addr, SocketAddr};
use std::time::Duration;

use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::{TcpStream, UdpSocket};
use tokio::time::timeout;
use tracing::debug;

use crate::session::Token;

/// The address the bridge sends to for a forwarder bound at `bound`: the same port on loopback,
/// since a wildcard address cannot be sent to.
pub fn forwarder_address(bound: SocketAddr) -> SocketAddr {
    let ip = match bound.ip() {
        IpAddr::V4(ip) if ip.is_unspecified() => IpAddr::V4(Ipv4Addr::LOCALHOST),
        IpAddr::V6(ip) if ip.is_unspecified() => IpAddr::V6(Ipv6Addr::LOCALHOST),
        ip => ip,
    };
    SocketAddr::new(ip, bound.port())
}

/// Carries frames between `stream` and the forwarder at `forwarder` until either side stops, or
/// until nothing has crossed in either direction for `idle_window` (zero disables that check).
pub async fn run(stream: TcpStream, token: Token, forwarder: SocketAddr, idle_window: Duration) -> std::io::Result<()> {
    let local: SocketAddr = match forwarder {
        SocketAddr::V4(_) => (Ipv4Addr::LOCALHOST, 0).into(),
        SocketAddr::V6(_) => (Ipv6Addr::LOCALHOST, 0).into(),
    };
    let socket = UdpSocket::bind(local).await?;
    socket.connect(forwarder).await?;
    socket.send(&token).await?;
    debug!("carrying an end's datagrams over TCP");

    let (mut reader, mut writer) = stream.into_split();
    let up = async {
        let mut datagram = token.to_vec();
        loop {
            let length = within(idle_window, reader.read_u16()).await? as usize;
            datagram.truncate(token.len());
            datagram.resize(token.len() + length, 0);
            within(idle_window, reader.read_exact(&mut datagram[token.len()..])).await?;
            // A full socket buffer drops the datagram, as a congested UDP path would.
            let _ = socket.send(&datagram).await;
        }
        #[allow(unreachable_code)]
        Ok::<(), std::io::Error>(())
    };
    let down = async {
        let mut buffer = vec![0u8; 2 + u16::MAX as usize];
        loop {
            let length = within(idle_window, socket.recv(&mut buffer[2..])).await?;
            buffer[..2].copy_from_slice(&(length as u16).to_be_bytes());
            writer.write_all(&buffer[..2 + length]).await?;
        }
        #[allow(unreachable_code)]
        Ok::<(), std::io::Error>(())
    };
    tokio::select! {
        result = up => result,
        result = down => result,
    }
}

/// Each direction times out on its own, so a phone that only receives (a still picture) is kept as
/// long as its keepalive frames keep arriving.
async fn within<T>(window: Duration, work: impl std::future::Future<Output = std::io::Result<T>>) -> std::io::Result<T> {
    if window.is_zero() {
        return work.await;
    }
    timeout(window, work)
        .await
        .map_err(|_| std::io::Error::new(std::io::ErrorKind::TimedOut, "nothing crossed the bridge"))?
}

#[cfg(test)]
mod tests;
