//! Cross platform networking for the host: identity, rustls configuration and mDNS. Builds and tests on any OS.

pub mod identity;
pub mod mdns;
pub mod quic;
pub mod socket;
pub mod tls;
