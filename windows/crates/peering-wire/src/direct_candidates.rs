//! Addresses at which one end can be reached without the relay, announced on the control stream so the other end can move its
//! session there. Each is `host:port`, an IPv4 literal. Mirrors `DirectCandidates.swift`.

use serde::{Deserialize, Serialize};

use crate::framing::{Frame, MessageKind};

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct DirectCandidates {
    pub addresses: Vec<String>,
}

impl DirectCandidates {
    /// The frame announcing `addresses`, or `None` when there is nothing to announce.
    pub fn frame(addresses: Vec<String>) -> Option<Frame> {
        if addresses.is_empty() {
            return None;
        }
        // A struct of strings: serialising cannot fail.
        let payload = serde_json::to_vec(&Self { addresses }).ok()?;
        Some(Frame::new(MessageKind::DirectCandidates, payload))
    }
}

/// Splits `host:port`, refusing anything that is not an IPv4 literal with a port, so a malformed announcement is dropped
/// rather than probed.
pub fn parse(address: &str) -> Option<(std::net::Ipv4Addr, u16)> {
    let (host, port) = address.rsplit_once(':')?;
    let port: u16 = port.parse().ok().filter(|port| *port != 0)?;
    Some((host.parse().ok()?, port))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_announcement_is_a_frame_of_the_addresses_key_as_swift_writes_it() {
        let frame = DirectCandidates::frame(vec!["192.168.1.20:51515".to_owned(), "10.0.0.4:51515".to_owned()]).expect("a frame");
        assert_eq!(frame.kind, MessageKind::DirectCandidates);
        assert_eq!(String::from_utf8(frame.payload).unwrap(), r#"{"addresses":["192.168.1.20:51515","10.0.0.4:51515"]}"#);
    }

    #[test]
    fn nothing_to_announce_is_no_frame() {
        assert_eq!(DirectCandidates::frame(Vec::new()), None);
    }

    #[test]
    fn a_host_and_port_split_and_anything_else_is_refused() {
        assert_eq!(parse("192.168.1.20:51515"), Some(("192.168.1.20".parse().unwrap(), 51515)));
        for refused in ["", "192.168.1.20", "192.168.1.20:", "192.168.1.20:0", "192.168.1.20:70000", "host.local:51515", "[::1]:51515", ":51515", "1.2.3:5"] {
            assert_eq!(parse(refused), None, "{refused:?}");
        }
    }

    #[test]
    fn what_swift_announces_decodes() {
        let announced: DirectCandidates = serde_json::from_str(r#"{"addresses":["203.0.113.5:40000"]}"#).unwrap();
        assert_eq!(announced.addresses, vec!["203.0.113.5:40000"]);
    }
}
