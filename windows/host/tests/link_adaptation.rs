mod support;

use std::sync::{Arc, Mutex};
use std::time::Duration;

use peering_core::ports::link::{LinkControl, LinkReading};
use peering_host::runtime::PeerInfo;
use peering_wire::command::RemoteCommand;
use support::*;

#[derive(Default)]
struct FakeLink {
    reading: Mutex<Option<LinkReading>>,
    parity: Mutex<Vec<usize>>,
}

impl FakeLink {
    fn set(&self, reading: Option<LinkReading>) {
        *self.reading.lock().expect("not poisoned") = reading;
    }

    fn parity(&self) -> Vec<usize> {
        self.parity.lock().expect("not poisoned").clone()
    }
}

impl LinkControl for FakeLink {
    fn reading(&self) -> Option<LinkReading> {
        *self.reading.lock().expect("not poisoned")
    }

    fn set_parity_group(&self, group: usize) {
        self.parity.lock().expect("not poisoned").push(group);
    }
}

fn clear_path(megabytes_per_second: u64) -> LinkReading {
    LinkReading { bandwidth_bytes_per_second: megabytes_per_second * 1_000_000, ..LinkReading::default() }
}

async fn linked_phone(harness: &Harness, link: &Arc<FakeLink>) -> Phone {
    linked_phone_at(harness, link, direct_peer()).await
}

async fn linked_phone_at(harness: &Harness, link: &Arc<FakeLink>, peer: PeerInfo) -> Phone {
    let phone = Phone::connect_linked(&harness.runtime, peer, link.clone());
    let (phone, result, _offer) = pair_over(phone, &harness.runtime, |client, secret| client.proof(secret)).await;
    assert!(result.accepted);
    phone
}

/// Lets the host's half-second governor tick run `seconds` of tokio's paused clock.
async fn let_governor_run(seconds: u64) {
    tokio::time::sleep(Duration::from_secs(seconds)).await;
    tokio::task::yield_now().await;
}

#[test]
fn a_link_with_no_measurement_leaves_the_encoder_to_the_phones_own_figure() {
    run_paused(async {
        let harness = harness();
        let link = Arc::new(FakeLink::default());
        let _phone = linked_phone(&harness, &link).await;

        let_governor_run(3).await;

        assert_eq!(harness.runtime.bitrate_ceiling_kbps(), None);
    });
}

#[test]
fn a_clear_path_lifts_the_encoder_to_what_the_link_is_estimated_to_carry() {
    run_paused(async {
        let harness = harness();
        let link = Arc::new(FakeLink::default());
        link.set(Some(clear_path(2)));
        let _phone = linked_phone(&harness, &link).await;

        // Within the warm-up, where only a measurement raises the rate, so the figure is the estimate itself.
        let_governor_run(1).await;

        // 2 MB/s is 16 Mbit/s and the governor allows 60 % of the estimate.
        assert_eq!(harness.runtime.bitrate_ceiling_kbps(), Some(9_600));
        // With no queue it then keeps climbing toward the ceiling, as on the Mac.
        let_governor_run(3).await;
        assert!(harness.runtime.bitrate_ceiling_kbps().is_some_and(|kbps| kbps > 9_600));
    });
}

#[test]
fn a_queue_on_the_link_drops_the_encoder_below_what_was_delivered() {
    run_paused(async {
        let harness = harness();
        let link = Arc::new(FakeLink::default());
        link.set(Some(clear_path(4)));
        let _phone = linked_phone(&harness, &link).await;
        let_governor_run(3).await;
        let before = harness.runtime.bitrate_ceiling_kbps().expect("the clear path set a ceiling");

        link.set(Some(LinkReading {
            backlog_bytes: 2_000_000,
            delivery_rate_bytes_per_second: 500_000,
            bandwidth_bytes_per_second: 500_000,
            ..LinkReading::default()
        }));
        let_governor_run(1).await;

        let after = harness.runtime.bitrate_ceiling_kbps().expect("still capped");
        assert!(after < before, "{after} not below {before}");
        // 500 kB/s is 4 Mbit/s and the backoff keeps 70 % of what was delivered, 2 800. The queue is still there at the second of
        // the two decisions, which keeps 85 % of that.
        assert_eq!(after, 2_380);
    });
}

#[test]
fn a_queue_on_a_shared_network_never_cuts_the_picture_below_three_megabits() {
    run_paused(async {
        let harness = harness();
        let link = Arc::new(FakeLink::default());
        link.set(Some(clear_path(4)));
        let _phone = linked_phone_at(&harness, &link, direct_peer_at("192.168.1.20")).await;
        let_governor_run(3).await;

        link.set(Some(LinkReading { peer: "192.168.1.20".parse().ok(), ..queued_path() }));
        let_governor_run(4).await;

        assert!(harness.runtime.bitrate_ceiling_kbps().is_some_and(|kbps| kbps >= 3_000));
    });
}

fn queued_path() -> LinkReading {
    LinkReading {
        backlog_bytes: 2_000_000,
        delivery_rate_bytes_per_second: 50_000,
        bandwidth_bytes_per_second: 50_000,
        ..LinkReading::default()
    }
}

#[test]
fn a_session_that_moves_from_the_relay_onto_the_lan_gets_the_lan_floor() {
    run_paused(async {
        let harness = harness();
        let link = Arc::new(FakeLink::default());
        link.set(Some(clear_path(4)));
        let _phone = linked_phone_at(&harness, &link, PeerInfo { via_relay: true, ..direct_peer() }).await;
        let_governor_run(3).await;

        link.set(Some(LinkReading { peer: "192.168.1.20".parse().ok(), ..queued_path() }));
        let_governor_run(4).await;

        assert!(harness.runtime.bitrate_ceiling_kbps().is_some_and(|kbps| kbps >= 3_000), "a floor chosen at the first packet kept 400");
    });
}

#[test]
fn a_session_that_moves_from_wifi_to_cellular_loses_the_lan_floor() {
    run_paused(async {
        let harness = harness();
        let link = Arc::new(FakeLink::default());
        link.set(Some(clear_path(4)));
        let _phone = linked_phone_at(&harness, &link, direct_peer_at("192.168.1.20")).await;
        let_governor_run(3).await;

        link.set(Some(LinkReading { peer: "203.0.113.9".parse().ok(), ..queued_path() }));
        let_governor_run(8).await;

        assert!(harness.runtime.bitrate_ceiling_kbps().is_some_and(|kbps| kbps < 3_000), "a floor chosen at the first packet kept 3000");
    });
}

#[test]
fn the_ceiling_goes_when_the_phone_leaves() {
    run_paused(async {
        let harness = harness();
        let link = Arc::new(FakeLink::default());
        link.set(Some(clear_path(2)));
        let phone = linked_phone(&harness, &link).await;
        let_governor_run(3).await;
        assert!(harness.runtime.bitrate_ceiling_kbps().is_some());

        drop(phone);
        let_governor_run(2).await;

        assert_eq!(harness.runtime.bitrate_ceiling_kbps(), None);
    });
}

#[test]
fn a_parity_group_the_phone_asks_for_is_clamped_and_given_to_the_link() {
    run(async {
        let harness = harness();
        let link = Arc::new(FakeLink::default());
        let mut phone = linked_phone(&harness, &link).await;

        for asked in [6, 99, -1] {
            phone.send_command(&RemoteCommand::SetParityGroup { group: asked }).await;
        }
        phone.sync().await;

        assert_eq!(link.parity(), vec![6, 32, 3]);
    });
}

#[test]
fn a_link_that_loses_packets_is_given_more_repair_data_without_the_phone_asking() {
    run_paused(async {
        let harness = harness();
        let link = Arc::new(FakeLink::default());
        link.set(Some(clear_path(4)));
        let _phone = linked_phone(&harness, &link).await;
        let_governor_run(1).await;

        // Eight percent lost since the last reading.
        link.set(Some(LinkReading { sent_bytes: 1_000_000, lost_bytes: 80_000, ..clear_path(4) }));
        let_governor_run(2).await;

        assert_eq!(link.parity(), vec![4]);
    });
}

#[test]
fn a_parity_request_on_a_transport_with_no_link_is_ignored_and_the_session_stays_up() {
    run(async {
        let harness = harness();
        let mut phone = paired_phone(&harness.runtime).await;
        phone.send_command(&RemoteCommand::SetParityGroup { group: 6 }).await;
        phone.send_command(&RemoteCommand::SetAudioEnabled { enabled: false }).await;
        phone.sync().await;
    });
}
