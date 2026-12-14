//! The hardware addresses a phone sends a Wake-on-LAN packet to, and the IP addresses the host must not announce. Which
//! adapters count is decided here and tested on any OS; `addresses/sys.rs` lists the adapters.

use std::net::{IpAddr, Ipv4Addr};

mod share;
#[cfg(windows)]
mod sys;

pub use share::{announced_candidates, share_by_kind, tailnet_candidates, Pools, ANNOUNCED_LIMIT};
#[cfg(windows)]
pub use sys::adapter_addresses;

/// `IF_TYPE_ETHERNET_CSMACD`.
const ETHERNET: u32 = 6;
/// `IF_TYPE_IEEE80211`.
const WIFI: u32 = 71;

/// One network adapter as the operating system reports it.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Adapter {
    pub interface_type: u32,
    pub physical_address: Vec<u8>,
    /// The friendly name and the driver description, which is where a VPN or virtual switch gives itself away.
    pub label: String,
    pub up: bool,
    pub ipv4: Vec<Ipv4Addr>,
}

/// Name fragments of adapters a phone on the Wi-Fi cannot reach, which Windows still reports as Ethernet.
const VIRTUAL_MARKERS: [&str; 25] = [
    "vethernet", "hyper-v", "virtualbox", "vmware", "vmnet", "wsl", "docker", "tap-windows", "tap-", "wintun", "wireguard",
    "openvpn", "nordlynx", "tailscale", "zerotier", "hamachi", "radmin", "anyconnect", "fortinet", "vpn", "npcap", "loopback",
    "wi-fi direct", "bluetooth", "personal area network",
];

fn is_reachable_from_lan(adapter: &Adapter) -> bool {
    if !adapter.up || !matches!(adapter.interface_type, ETHERNET | WIFI) {
        return false;
    }
    let label = adapter.label.to_lowercase();
    !VIRTUAL_MARKERS.iter().any(|marker| label.contains(marker))
}

/// A link-local address (169.254.x.x, what an adapter holds while DHCP has not answered) is reachable from no other machine
/// that is not on the same cable, and counting it would hide the fallback below.
fn is_routable(address: &Ipv4Addr) -> bool {
    !address.is_link_local() && !address.is_unspecified()
}

/// The IPv4 addresses the host must leave out of its mDNS record: every address of an adapter a phone on the same
/// network could not use. A client resolves one address from the record, so one unreachable address is a connect timeout.
/// An address that a reachable adapter also holds is kept. When no adapter looks reachable (the PC's only LAN address may sit
/// on a Hyper-V external switch, which is named like a virtual one) nothing is hidden, since announcing a wrong address is
/// better than announcing none.
pub fn addresses_to_hide(adapters: &[Adapter]) -> Vec<IpAddr> {
    let keep: Vec<Ipv4Addr> =
        adapters.iter().filter(|a| is_reachable_from_lan(a)).flat_map(|a| a.ipv4.iter().copied()).filter(is_routable).collect();
    if keep.is_empty() {
        return Vec::new();
    }
    let mut hidden: Vec<IpAddr> = Vec::new();
    for address in adapters.iter().flat_map(|a| a.ipv4.iter().copied()) {
        if !keep.contains(&address) && !hidden.contains(&IpAddr::V4(address)) {
            hidden.push(IpAddr::V4(address));
        }
    }
    hidden
}

/// The addresses a phone on the same network can reach this PC at: the private IPv4 addresses of its up Ethernet and Wi-Fi
/// adapters, minus virtual ones and link-local ones. A public address is left out because the relay already tells the phone
/// the one it sees, and a tunnel's is out of the phone's reach.
pub fn lan_candidates(adapters: &[Adapter]) -> Vec<Ipv4Addr> {
    let mut found: Vec<Ipv4Addr> = Vec::new();
    for adapter in adapters.iter().filter(|adapter| is_reachable_from_lan(adapter)) {
        for address in adapter.ipv4.iter().filter(|address| is_routable(address) && address.is_private()) {
            if !found.contains(address) {
                found.push(*address);
            }
        }
    }
    found
}

/// `aa:bb:cc:dd:ee:ff` for a six byte address that is not all zeros, as the Mac host writes it.
pub fn format_address(bytes: &[u8]) -> Option<String> {
    if bytes.len() != 6 || bytes.iter().all(|byte| *byte == 0) {
        return None;
    }
    Some(bytes.iter().map(|byte| format!("{byte:02x}")).collect::<Vec<_>>().join(":"))
}

/// Ethernet and Wi-Fi adapters only (a tunnel or a loopback cannot be woken), each address once, in adapter order.
pub fn wake_addresses(adapters: &[Adapter]) -> Vec<String> {
    let mut addresses: Vec<String> = Vec::new();
    for adapter in adapters.iter().filter(|adapter| matches!(adapter.interface_type, ETHERNET | WIFI)) {
        if let Some(address) = format_address(&adapter.physical_address) {
            if !addresses.contains(&address) {
                addresses.push(address);
            }
        }
    }
    addresses
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_lan_candidates_are_the_private_addresses_of_reachable_adapters_once_each() {
        let adapters = [
            networked(WIFI, "Wi-Fi", true, &[[192, 168, 1, 20], [169, 254, 7, 7]]),
            networked(ETHERNET, "Ethernet", true, &[[10, 0, 0, 4], [192, 168, 1, 20], [203, 0, 113, 9]]),
            networked(ETHERNET, "vEthernet (WSL)", true, &[[172, 28, 0, 1]]),
            networked(WIFI, "Wi-Fi 2", false, &[[192, 168, 9, 9]]),
        ];
        let found: Vec<String> = lan_candidates(&adapters).iter().map(ToString::to_string).collect();
        assert_eq!(found, ["192.168.1.20", "10.0.0.4"]);
    }

    #[test]
    fn a_pc_with_no_usable_adapter_has_no_lan_candidates() {
        assert!(lan_candidates(&[]).is_empty());
        assert!(lan_candidates(&[networked(WIFI, "Wi-Fi", true, &[[8, 8, 8, 8]])]).is_empty());
    }

    fn adapter(interface_type: u32, address: &[u8]) -> Adapter {
        Adapter { interface_type, physical_address: address.to_vec(), label: String::new(), up: true, ipv4: Vec::new() }
    }

    fn networked(interface_type: u32, label: &str, up: bool, ipv4: &[[u8; 4]]) -> Adapter {
        Adapter {
            interface_type,
            physical_address: Vec::new(),
            label: label.to_owned(),
            up,
            ipv4: ipv4.iter().map(|octets| Ipv4Addr::from(*octets)).collect(),
        }
    }

    #[test]
    fn a_link_local_address_neither_counts_as_reachable_nor_is_announced() {
        let adapters = [networked(71, "Wi-Fi", true, &[[192, 168, 1, 20], [169, 254, 3, 4]]), networked(6, "Ethernet", true, &[[169, 254, 9, 9]])];
        assert_eq!(addresses_to_hide(&adapters), vec![IpAddr::from([169, 254, 3, 4]), IpAddr::from([169, 254, 9, 9])]);
        assert!(addresses_to_hide(&[networked(6, "Ethernet", true, &[[169, 254, 9, 9]])]).is_empty());
    }

    #[test]
    fn wifi_direct_and_bluetooth_adapters_are_hidden() {
        let adapters = [
            networked(71, "Wi-Fi", true, &[[192, 168, 1, 20]]),
            networked(71, "Microsoft Wi-Fi Direct Virtual Adapter", true, &[[192, 168, 137, 1]]),
            networked(6, "Bluetooth Device (Personal Area Network)", true, &[[169, 254, 5, 5]]),
        ];
        assert_eq!(addresses_to_hide(&adapters).len(), 2);
    }

    #[test]
    fn a_vpn_and_a_virtual_switch_are_hidden_and_the_lan_adapter_is_kept() {
        let adapters = [
            networked(71, "Wi-Fi", true, &[[192, 168, 1, 20]]),
            networked(6, "vEthernet (WSL)", true, &[[172, 20, 0, 1]]),
            networked(6, "NordLynx", true, &[[10, 5, 0, 2]]),
            networked(131, "Tunnel", true, &[[10, 9, 0, 2]]),
        ];
        let hidden = addresses_to_hide(&adapters);
        assert_eq!(hidden.len(), 3);
        assert!(!hidden.contains(&IpAddr::from([192, 168, 1, 20])));
        assert!(hidden.contains(&IpAddr::from([172, 20, 0, 1])));
        assert!(hidden.contains(&IpAddr::from([10, 5, 0, 2])));
    }

    #[test]
    fn an_adapter_that_is_down_is_hidden_while_another_serves_the_lan() {
        let adapters = [networked(6, "Ethernet", false, &[[169, 254, 3, 4]]), networked(71, "Wi-Fi", true, &[[192, 168, 1, 20]])];
        assert_eq!(addresses_to_hide(&adapters), [IpAddr::from([169, 254, 3, 4])]);
    }

    #[test]
    fn nothing_is_hidden_when_no_adapter_looks_reachable() {
        let adapters = [networked(6, "vEthernet (External)", true, &[[192, 168, 1, 20]]), networked(131, "Tunnel", true, &[[10, 9, 0, 2]])];
        assert!(addresses_to_hide(&adapters).is_empty());
    }

    #[test]
    fn an_address_a_lan_adapter_also_holds_is_never_hidden() {
        let adapters = [networked(6, "Ethernet", true, &[[10, 0, 0, 5]]), networked(6, "Corp VPN", true, &[[10, 0, 0, 5]])];
        assert!(addresses_to_hide(&adapters).is_empty());
    }

    #[test]
    fn an_address_is_lowercase_hex_pairs_joined_by_colons() {
        assert_eq!(format_address(&[0xAA, 0xBB, 0x0C, 0xDD, 0xEE, 0xFF]).as_deref(), Some("aa:bb:0c:dd:ee:ff"));
    }

    #[test]
    fn an_all_zero_or_wrong_length_address_is_not_one() {
        assert_eq!(format_address(&[0; 6]), None);
        assert_eq!(format_address(&[1, 2, 3]), None);
        assert_eq!(format_address(&[1; 8]), None);
    }

    #[test]
    fn ethernet_and_wifi_count_and_a_tunnel_does_not() {
        let adapters = [
            adapter(6, &[1, 2, 3, 4, 5, 6]),
            adapter(71, &[6, 5, 4, 3, 2, 1]),
            adapter(131, &[9, 9, 9, 9, 9, 9]),
            adapter(24, &[0; 6]),
        ];
        assert_eq!(wake_addresses(&adapters), ["01:02:03:04:05:06", "06:05:04:03:02:01"]);
    }

    #[test]
    fn an_address_two_adapters_share_is_listed_once() {
        let adapters = [adapter(6, &[1, 2, 3, 4, 5, 6]), adapter(6, &[1, 2, 3, 4, 5, 6])];
        assert_eq!(wake_addresses(&adapters), ["01:02:03:04:05:06"]);
    }
}
