//! What one UDP meter tick does with a session, decided without touching quota or any lock.
//!
//! The rules are the splice's: the clock starts when both ends are present (here, both heard over
//! UDP) and runs only up to the last datagram, so a session that falls silent stops costing at its
//! last datagram. A session with a running splice is skipped because the splice meters it.

use std::time::Instant;

use super::routes::Heard;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub(super) struct Observed {
    pub paired: bool,
    /// Whether the session's UDP meter has started.
    pub metered: bool,
    /// The latest datagram an earlier tick saw, kept because the routes can be reaped first.
    pub last_datagram: Option<Instant>,
    pub heard: Heard,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub(super) enum Tick {
    /// Nothing to charge this time. `last_datagram` is what the session should remember.
    Skip { last_datagram: Option<Instant> },
    /// Charge the meter up to `through`, starting it at `start_at` first when it has not started.
    Charge { start_at: Option<Instant>, through: Instant },
}

pub(super) fn tick(observed: Observed) -> Tick {
    if observed.paired {
        return Tick::Skip { last_datagram: observed.last_datagram };
    }
    let last_datagram = observed.last_datagram.max(observed.heard.last);
    let Some(through) = last_datagram else { return Tick::Skip { last_datagram } };
    if observed.metered {
        return Tick::Charge { start_at: None, through };
    }
    match observed.heard.both_since {
        Some(started) => Tick::Charge { start_at: Some(started), through },
        None => Tick::Skip { last_datagram },
    }
}

/// Whether what a charge left means the session must end. `None` is an unlimited plan.
pub(super) fn is_spent(remaining: Option<u64>) -> bool {
    remaining == Some(0)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::time::Duration;

    fn at(seconds: u64) -> Instant {
        Instant::now() - Duration::from_secs(3600) + Duration::from_secs(seconds)
    }

    fn observed(heard: Heard) -> Observed {
        Observed { paired: false, metered: false, last_datagram: None, heard }
    }

    #[test]
    fn one_end_alone_is_not_charged_but_its_datagram_is_remembered() {
        let base = at(0);
        let tick = tick(observed(Heard { last: Some(base), both_since: None }));
        assert_eq!(tick, Tick::Skip { last_datagram: Some(base) });
    }

    #[test]
    fn both_ends_heard_starts_the_meter_where_both_were_present() {
        let (both, last) = (at(5), at(20));
        let tick = tick(observed(Heard { last: Some(last), both_since: Some(both) }));
        assert_eq!(tick, Tick::Charge { start_at: Some(both), through: last });
    }

    #[test]
    fn a_running_meter_charges_to_the_latest_datagram_even_after_the_routes_are_gone() {
        let remembered = at(40);
        let input = Observed { paired: false, metered: true, last_datagram: Some(remembered), heard: Heard::default() };
        assert_eq!(tick(input), Tick::Charge { start_at: None, through: remembered });
    }

    #[test]
    fn a_spliced_session_is_left_to_its_splice() {
        let input = Observed { paired: true, metered: true, last_datagram: None, heard: Heard { last: Some(at(1)), both_since: Some(at(1)) } };
        assert_eq!(tick(input), Tick::Skip { last_datagram: None });
    }

    #[test]
    fn only_a_bounded_plan_with_nothing_left_is_spent() {
        assert!(is_spent(Some(0)));
        assert!(!is_spent(Some(1)));
        assert!(!is_spent(None));
    }
}
