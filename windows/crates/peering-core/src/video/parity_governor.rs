//! Sets how much parity a QUIC link carries from the loss its sender measures. A connection counts its lost bytes from its
//! start, so the loss is read over the last few seconds. One governor serves one connection. Mirrors `ParityGovernor.swift`.

use std::collections::VecDeque;
use std::net::SocketAddr;

use peering_wire::chunks::PARITY_GROUP_SIZE;
use peering_wire::parity_policy::group_for_loss;

use crate::ports::link::LinkReading;

/// Five seconds of readings at two a second.
const WINDOW_READINGS: usize = 10;
/// About a hundred packets: over fewer, one lost packet reads as a lossy link.
const LEAST_SENT_BYTES: u64 = 120_000;

struct Totals {
    sent: u64,
    lost: u64,
}

pub struct ParityGovernor {
    path: Option<SocketAddr>,
    readings: VecDeque<Totals>,
    group: usize,
}

impl Default for ParityGovernor {
    fn default() -> Self {
        Self { path: None, readings: VecDeque::new(), group: PARITY_GROUP_SIZE }
    }
}

impl ParityGovernor {
    /// One reading of the link's running totals. The new group when it changed.
    pub fn group_for(&mut self, reading: &LinkReading) -> Option<usize> {
        // Another path has totals of its own.
        if self.path != reading.path {
            self.path = reading.path;
            self.readings.clear();
        }
        self.readings.push_back(Totals { sent: reading.sent_bytes, lost: reading.lost_bytes });
        if self.readings.len() > WINDOW_READINGS + 1 {
            self.readings.pop_front();
        }
        let first = self.readings.front()?;
        let sent = reading.sent_bytes.checked_sub(first.sent).filter(|sent| *sent >= LEAST_SENT_BYTES)?;
        let lost = reading.lost_bytes.checked_sub(first.lost)?;

        let wanted = group_for_loss(lost as f64 / sent as f64);
        // More protection at once, less only after a whole window has been clean.
        let less_protection_is_due = wanted > self.group && self.readings.len() > WINDOW_READINGS;
        if wanted >= self.group && !less_protection_is_due {
            return None;
        }
        self.group = wanted;
        Some(wanted)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn sample_on(path: &str, sent: u64, lost: u64) -> LinkReading {
        LinkReading { sent_bytes: sent, lost_bytes: lost, path: path.parse().ok(), ..LinkReading::default() }
    }

    fn sample(sent: u64, lost: u64) -> LinkReading {
        sample_on("192.0.2.1:4000", sent, lost)
    }

    /// What each of `count` readings answers on a link that sends 200 kB and loses `loss_percent` of it between two readings.
    fn answers(governor: &mut ParityGovernor, count: u64, loss_percent: u64, start: (u64, u64)) -> Vec<Option<usize>> {
        (0..count)
            .map(|index| governor.group_for(&sample(start.0 + index * 200_000, start.1 + index * 2_000 * loss_percent)))
            .collect()
    }

    #[test]
    fn a_link_that_starts_losing_packets_is_protected_on_the_next_reading_and_told_once() {
        for (loss_percent, group) in [(3, 6), (8, 4)] {
            let answered = answers(&mut ParityGovernor::default(), 4, loss_percent, (0, 0));
            assert_eq!(answered, [None, Some(group), None, None], "{loss_percent} percent");
        }
    }

    #[test]
    fn a_clean_link_gives_up_protection_only_after_five_clean_seconds() {
        let answered = answers(&mut ParityGovernor::default(), 12, 0, (0, 0));
        assert_eq!(answered[..10], [None; 10]);
        assert_eq!(answered[10..], [Some(20), None]);
    }

    #[test]
    fn loss_from_long_ago_is_forgotten() {
        let mut governor = ParityGovernor::default();
        answers(&mut governor, 5, 8, (0, 0));
        let later = answers(&mut governor, 14, 0, (1_000_000, 64_000));
        assert_eq!(later.into_iter().flatten().last(), Some(20));
    }

    #[test]
    fn a_few_packets_say_nothing_about_a_link() {
        let mut governor = ParityGovernor::default();
        governor.group_for(&sample(0, 0));
        assert_eq!(governor.group_for(&sample(119_999, 60_000)), None);
        assert_eq!(governor.group_for(&sample(120_000, 60_000)), Some(4));
    }

    #[test]
    fn another_paths_totals_are_not_compared_with_the_last_ones() {
        let mut governor = ParityGovernor::default();
        governor.group_for(&sample(0, 0));
        assert_eq!(governor.group_for(&sample_on("192.0.2.2:4000", 1_000_000, 500_000)), None);
        assert_eq!(governor.group_for(&sample_on("192.0.2.2:4000", 1_200_000, 500_000)), None);
    }

    #[test]
    fn totals_that_went_backwards_are_not_a_measurement() {
        let mut governor = ParityGovernor::default();
        governor.group_for(&sample(1_000_000, 500_000));
        assert_eq!(governor.group_for(&sample(500_000, 0)), None);
        assert_eq!(governor.group_for(&sample(1_500_000, 0)), None);
    }
}
