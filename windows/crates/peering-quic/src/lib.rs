//! Peering's frame protocol over one QUIC connection, with no sockets and no clock of its own.
//! Mirrors `apple/RemoteCore/Sources/RemoteCore/Quic`.

pub mod stream_class;
pub mod config;
pub mod connection;
pub mod direct_probe;
pub mod session;
pub mod listener;
pub mod relay_stream;

#[cfg(any(test, feature = "testing"))]
pub mod testing;
