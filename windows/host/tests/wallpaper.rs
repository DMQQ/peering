//! The wallpaper a phone is sent for its connecting screen: only to a phone that said it reads them, and only when there is one.

mod support;

use std::sync::Arc;

use peering_core::fakes::wallpaper::FixedWallpaper;
use peering_host::runtime::HostExtras;
use peering_wire::framing::{Frame, MessageKind};
use peering_wire::handshake::ClientHello;
use support::*;

const JPEG: [u8; 6] = [0xFF, 0xD8, 1, 2, 3, 0xFF];

fn harness_with_wallpaper(bytes: Option<Vec<u8>>) -> Harness {
    harness_with_extras(HostExtras { wallpaper: Arc::new(FixedWallpaper(bytes)), ..Default::default() })
}

fn reading_hello(reads: Option<bool>) -> Frame {
    let hello = ClientHello {
        client_id: CLIENT_ID.to_owned(),
        client_name: CLIENT_NAME.to_owned(),
        protocol_version: peering_core::session::handshake::PROTOCOL_VERSION,
        wants_pairing: true,
        reads_wallpaper: reads,
        ..ClientHello::default()
    };
    encode_json(MessageKind::ClientHello, &hello)
}

async fn reconnect(harness: &Harness, reads: Option<bool>) -> Phone {
    let mut phone = Phone::connect(&harness.runtime, direct_peer());
    phone.send(role_frame(CONTROL_ROLE)).await;
    phone.send(reading_hello(reads)).await;
    phone
}

#[test]
fn a_phone_that_reads_wallpapers_is_sent_the_jpeg_once_it_is_connected() {
    run(async {
        let harness = harness_with_wallpaper(Some(JPEG.to_vec()));
        drop(paired_phone(&harness.runtime).await);
        let mut phone = reconnect(&harness, Some(true)).await;
        assert_eq!(phone.next_of(MessageKind::Wallpaper).await.payload, JPEG);
    });
}

#[test]
fn a_phone_that_did_not_say_it_reads_wallpapers_is_never_sent_one() {
    run(async {
        let harness = harness_with_wallpaper(Some(JPEG.to_vec()));
        drop(paired_phone(&harness.runtime).await);
        for reads in [None, Some(false)] {
            let mut phone = reconnect(&harness, reads).await;
            phone.next_of(MessageKind::Catalog).await;
            for _ in 0..200 {
                tokio::task::yield_now().await;
            }
            assert!(!phone.sync_seeing(MessageKind::Wallpaper).await, "reads: {reads:?}");
        }
    });
}

#[test]
fn a_host_with_no_still_wallpaper_sends_nothing() {
    run(async {
        let harness = harness_with_wallpaper(None);
        drop(paired_phone(&harness.runtime).await);
        let mut phone = reconnect(&harness, Some(true)).await;
        phone.next_of(MessageKind::Catalog).await;
        for _ in 0..200 {
            tokio::task::yield_now().await;
        }
        assert!(!phone.sync_seeing(MessageKind::Wallpaper).await);
    });
}
