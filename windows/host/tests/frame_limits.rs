//! How large a frame the host reads before a peer has proved who it is, and after.

mod support;

use peering_wire::framing::{Frame, MessageKind, UNPROVEN_PEER_FRAME_LIMIT};
use support::*;

#[test]
fn a_peer_that_has_not_authenticated_is_closed_for_a_frame_past_the_unproven_limit() {
    run(async {
        let harness = harness();
        let mut phone = Phone::connect(&harness.runtime, direct_peer());
        phone.send(role_frame(CONTROL_ROLE)).await;
        // Only the header of a frame declared at 8 MiB: without the cap the host would wait for the rest of it.
        let mut header = (8u32 * 1024 * 1024).to_be_bytes().to_vec();
        header.push(MessageKind::Ping as u8);
        phone.send_raw(&header).await;
        while phone.try_next().await.is_some() {}
    });
}

#[test]
fn an_authorised_phone_may_send_a_frame_past_the_unproven_limit() {
    run(async {
        let harness = harness();
        let mut phone = paired_phone(&harness.runtime).await;
        phone.send(Frame::new(MessageKind::Ping, vec![0; UNPROVEN_PEER_FRAME_LIMIT as usize * 2])).await;
        phone.sync().await;
    });
}
