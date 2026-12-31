use super::tests::{configs, coordinator, display_source, frames, push};
use super::*;

/// A picture running since 0.1 s, which spent none of the allowance: a new source starts with a keyframe of its own.
fn watched_display() -> VideoCoordinator<crate::fakes::capture::FakeCapture, crate::fakes::encoder::FakeEncoder> {
    let mut coordinator = coordinator();
    coordinator.set_source(display_source(1), 0.0).unwrap();
    coordinator.attach("phone");
    push(&mut coordinator, &[1]);
    coordinator.pump(0.1).unwrap();
    coordinator
}

#[test]
fn a_phone_that_keeps_asking_gets_three_keyframes_and_then_one_as_the_oldest_leaves_the_window() {
    let mut coordinator = watched_display();
    let mut keyframes_at = Vec::new();
    for pass in 1..=40u32 {
        let now = 1.0 + f64::from(pass) * 0.125;
        coordinator.request_resync();
        push(&mut coordinator, &[u64::from(pass) + 1]);
        let outputs = coordinator.pump(now).unwrap();
        if frames(&outputs).iter().any(|frame| frame.is_keyframe) {
            assert_eq!(configs(&outputs).len(), 1, "a keyframe asked for comes with its description");
            keyframes_at.push(now);
        }
    }
    assert_eq!(keyframes_at, [1.125, 1.25, 1.375, 4.125, 4.25, 4.375]);
}

#[test]
fn a_held_request_is_answered_on_a_still_screen() {
    let mut coordinator = watched_display();
    for now in [1.0, 1.25, 1.5, 1.75] {
        coordinator.request_resync();
        coordinator.pump(now).unwrap();
    }
    assert!(coordinator.pump(3.75).unwrap().is_empty());
    let outputs = coordinator.pump(4.0).unwrap();
    assert!(frames(&outputs)[0].is_keyframe);
}

#[test]
fn a_new_source_starts_with_a_keyframe_however_many_were_asked_for() {
    let mut coordinator = watched_display();
    for now in [1.0, 1.25, 1.5] {
        coordinator.request_resync();
        coordinator.pump(now).unwrap();
    }
    coordinator.set_source(display_source(2), 1.6).unwrap();
    push(&mut coordinator, &[9]);
    assert!(frames(&coordinator.pump(1.75).unwrap())[0].is_keyframe);
}

#[test]
fn a_resumed_picture_starts_with_a_keyframe_however_many_were_asked_for() {
    let mut coordinator = watched_display();
    for now in [1.0, 1.25, 1.5] {
        coordinator.request_resync();
        coordinator.pump(now).unwrap();
    }
    coordinator.set_video_enabled(false);
    coordinator.set_video_enabled(true);
    let outputs = coordinator.pump(1.75).unwrap();
    assert_eq!(configs(&outputs).len(), 1);
    assert!(frames(&outputs)[0].is_keyframe);
}
