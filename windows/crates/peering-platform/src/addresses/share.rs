//! The eight addresses the host announces, spent by kind. A shipped phone keeps only the first eight it is told (the Mac
//! builds its list to fit), so a crowded host must not let one kind fill them and starve another.

use std::net::Ipv4Addr;

use super::{lan_candidates, Adapter};

/// What a shipped phone keeps of an announcement.
pub const ANNOUNCED_LIMIT: usize = 8;
const LAN_SHARE: usize = 3;
const IPV6_SHARE: usize = 2;
const TAILNET_SHARE: usize = 2;
const FORWARD_SHARE: usize = 1;

/// Candidate addresses of one host, by the kind of path they open.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Pools<T> {
    pub lan: Vec<T>,
    pub ipv6: Vec<T>,
    pub tailnet: Vec<T>,
    /// The router's port forward.
    pub forward: Vec<T>,
}

impl<T> Default for Pools<T> {
    fn default() -> Self {
        Self { lan: Vec::new(), ipv6: Vec::new(), tailnet: Vec::new(), forward: Vec::new() }
    }
}

/// Each kind takes up to its share of [`ANNOUNCED_LIMIT`]; slots a kind leaves unused go to private addresses, then IPv6. The
/// result is in the order paths rank: private network, IPv6, router forward, Tailscale.
pub fn share_by_kind<T: Clone>(pools: &Pools<T>) -> Vec<T> {
    let mut lan = LAN_SHARE.min(pools.lan.len());
    let mut ipv6 = IPV6_SHARE.min(pools.ipv6.len());
    let tailnet = TAILNET_SHARE.min(pools.tailnet.len());
    let forward = FORWARD_SHARE.min(pools.forward.len());
    let mut spare = ANNOUNCED_LIMIT - (lan + ipv6 + tailnet + forward);
    let extra = spare.min(pools.lan.len() - lan);
    lan += extra;
    spare -= extra;
    ipv6 += spare.min(pools.ipv6.len() - ipv6);
    [(&pools.lan, lan), (&pools.ipv6, ipv6), (&pools.forward, forward), (&pools.tailnet, tailnet)]
        .into_iter()
        .flat_map(|(pool, count)| pool.iter().take(count).cloned())
        .collect()
}

/// Tailscale's range, which its tunnel hands out from and an ISP's carrier-grade NAT shares.
fn is_tailscale_address(address: &Ipv4Addr) -> bool {
    let [first, second, ..] = address.octets();
    first == 100 && (64..128).contains(&second)
}

/// The addresses of an up adapter that is Tailscale's own tunnel: a phone running Tailscale reaches the PC there.
pub fn tailnet_candidates(adapters: &[Adapter]) -> Vec<Ipv4Addr> {
    let mut found: Vec<Ipv4Addr> = Vec::new();
    for adapter in adapters.iter().filter(|adapter| adapter.up && adapter.label.to_lowercase().contains("tailscale")) {
        for address in adapter.ipv4.iter().filter(|address| is_tailscale_address(address)) {
            if !found.contains(address) {
                found.push(*address);
            }
        }
    }
    found
}

/// What this PC announces to a phone on the relay: its private addresses and its Tailscale one, fitted to the phone's limit.
pub fn announced_candidates(adapters: &[Adapter]) -> Vec<Ipv4Addr> {
    share_by_kind(&Pools { lan: lan_candidates(adapters), tailnet: tailnet_candidates(adapters), ..Pools::default() })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn numbered(prefix: &str, count: usize) -> Vec<String> {
        (1..=count).map(|n| format!("{prefix}{n}")).collect()
    }

    fn crowded() -> Pools<String> {
        Pools { lan: numbered("lan", 4), ipv6: numbered("v6-", 5), tailnet: numbered("ts", 2), forward: vec!["forward".to_owned()] }
    }

    #[test]
    fn a_crowded_host_announces_eight_with_every_kind_represented() {
        let list = share_by_kind(&crowded());
        assert_eq!(list, ["lan1", "lan2", "lan3", "v6-1", "v6-2", "forward", "ts1", "ts2"]);
    }

    #[test]
    fn a_kind_with_fewer_than_its_share_hands_the_spare_slots_to_private_addresses_then_ipv6() {
        let pools = Pools { tailnet: Vec::new(), forward: Vec::new(), ..crowded() };
        assert_eq!(share_by_kind(&pools), ["lan1", "lan2", "lan3", "lan4", "v6-1", "v6-2", "v6-3", "v6-4"]);
    }

    #[test]
    fn the_forward_is_offered_whenever_given_even_when_every_other_kind_is_full() {
        assert!(share_by_kind(&crowded()).contains(&"forward".to_owned()));
    }

    #[test]
    fn a_host_with_one_address_announces_it_alone() {
        let pools = Pools { lan: vec!["192.168.1.20".to_owned()], ..Pools::default() };
        assert_eq!(share_by_kind(&pools), ["192.168.1.20"]);
        assert!(share_by_kind(&Pools::<String>::default()).is_empty());
    }

    #[test]
    fn a_private_only_host_fills_the_eight_with_private_addresses() {
        let pools = Pools { lan: numbered("lan", 12), ..Pools::default() };
        assert_eq!(share_by_kind(&pools).len(), ANNOUNCED_LIMIT);
    }

    fn adapter(label: &str, up: bool, ipv4: [u8; 4]) -> Adapter {
        Adapter { interface_type: 131, physical_address: Vec::new(), label: label.to_owned(), up, ipv4: vec![Ipv4Addr::from(ipv4)] }
    }

    #[test]
    fn only_tailscales_own_up_tunnel_with_an_address_in_its_range_is_a_tailnet_candidate() {
        let adapters = [
            adapter("Tailscale", true, [100, 101, 102, 103]),
            adapter("Tailscale", false, [100, 64, 0, 1]),
            adapter("Corp VPN", true, [100, 70, 0, 1]),
            adapter("Tailscale", true, [100, 200, 0, 1]),
        ];
        assert_eq!(tailnet_candidates(&adapters), [Ipv4Addr::new(100, 101, 102, 103)]);
    }

    #[test]
    fn the_announcement_lists_private_addresses_before_the_tailnet_one() {
        let adapters = [
            adapter("Tailscale", true, [100, 101, 102, 103]),
            Adapter { interface_type: 71, physical_address: Vec::new(), label: "Wi-Fi".to_owned(), up: true, ipv4: vec![Ipv4Addr::new(192, 168, 1, 20)] },
        ];
        assert_eq!(announced_candidates(&adapters), [Ipv4Addr::new(192, 168, 1, 20), Ipv4Addr::new(100, 101, 102, 103)]);
    }
}
