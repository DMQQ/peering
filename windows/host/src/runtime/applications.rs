//! A phone's force-quit of a program. The rules of what may be ended are in `peering_core::application_quit`; this runs the
//! walk of the process table off the connection's thread and reports a refusal or a failure.

use peering_core::application_quit::{force_quit, QuitOutcome, QuitRefusal};

use super::connection::Connection;
use super::diagnostics;

impl Connection {
    pub(super) fn quit_application(&mut self, identifier: String) {
        let applications = self.shared.lock().applications.clone();
        let _detached = tokio::task::spawn_blocking(move || {
            if let Some(report) = describe(&identifier, force_quit(applications.as_ref(), &identifier)) {
                diagnostics::log(&report);
            }
        });
    }
}

/// What to write in the log for an outcome, or `None` when it went as asked.
fn describe(identifier: &str, outcome: QuitOutcome) -> Option<String> {
    match outcome {
        QuitOutcome::Ended { failed: 0, .. } | QuitOutcome::NotRunning => None,
        QuitOutcome::Ended { ended, failed } => Some(format!("could not end {failed} of {} process(es) of {identifier}", ended + failed)),
        QuitOutcome::Refused(QuitRefusal::Protected) => Some(format!("a phone asked to quit {identifier}, which this host never ends")),
        QuitOutcome::Refused(QuitRefusal::NotAProgram) => Some("a phone asked to quit something that is not a program name".to_owned()),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_clean_quit_and_a_program_already_gone_say_nothing() {
        assert_eq!(describe("a.exe", QuitOutcome::Ended { ended: 2, failed: 0 }), None);
        assert_eq!(describe("a.exe", QuitOutcome::NotRunning), None);
    }

    #[test]
    fn a_partial_quit_and_a_refusal_are_logged() {
        assert!(describe("a.exe", QuitOutcome::Ended { ended: 1, failed: 1 }).is_some_and(|text| text.contains("1 of 2")));
        assert!(describe("explorer.exe", QuitOutcome::Refused(QuitRefusal::Protected)).is_some());
    }
}
