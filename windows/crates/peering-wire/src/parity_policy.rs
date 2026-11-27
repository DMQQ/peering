//! How many data chunks one parity chunk covers, chosen from the loss the viewer measured: a clean link should not pay a tenth
//! of its bytes for protection it does not use, and a lossy one needs more than a tenth. Mirrors `ParityPolicy.swift`.

use crate::chunks::{ALLOWED_GROUPS, PARITY_GROUP_SIZE};

/// The group size for a measured loss fraction (0.02 is two percent).
pub fn group_for_loss(loss: f64) -> usize {
    match loss {
        l if l < 0.005 => 20,
        l if l < 0.02 => PARITY_GROUP_SIZE,
        l if l < 0.05 => 6,
        _ => 4,
    }
}

/// The figure arrives off the wire, so the sender clamps it rather than trusting the viewer.
pub fn clamped(requested: i64) -> usize {
    let requested = requested.clamp(*ALLOWED_GROUPS.start() as i64, *ALLOWED_GROUPS.end() as i64);
    requested as usize
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_clean_link_pays_for_little_protection() {
        assert_eq!(group_for_loss(0.0), 20);
        assert_eq!(group_for_loss(0.004), 20);
    }

    #[test]
    fn loss_moves_the_group_down_through_the_default_to_the_densest() {
        assert_eq!(group_for_loss(0.005), 10);
        assert_eq!(group_for_loss(0.019), 10);
        assert_eq!(group_for_loss(0.02), 6);
        assert_eq!(group_for_loss(0.049), 6);
        assert_eq!(group_for_loss(0.05), 4);
        assert_eq!(group_for_loss(0.5), 4);
    }

    #[test]
    fn a_requested_group_is_clamped_to_what_a_receiver_accepts() {
        assert_eq!(clamped(-5), 3);
        assert_eq!(clamped(0), 3);
        assert_eq!(clamped(3), 3);
        assert_eq!(clamped(10), 10);
        assert_eq!(clamped(32), 32);
        assert_eq!(clamped(33), 32);
        assert_eq!(clamped(i64::MAX), 32);
    }

    #[test]
    fn every_group_the_policy_picks_is_one_a_receiver_accepts() {
        for loss in [0.0, 0.004, 0.01, 0.03, 0.2] {
            assert!(ALLOWED_GROUPS.contains(&group_for_loss(loss)), "loss {loss}");
        }
    }
}
