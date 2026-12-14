//! Where the runtime writes what went wrong. A release build has no console, so anything a person must see also goes to
//! the snapshot's problems; this is for a run started from a terminal, and the log file for everything else.

use std::io::Write;

pub fn log(message: &str) {
    // A closed stderr is the normal case for a windowed process, and there is nowhere else to say so.
    let _ignored = writeln!(std::io::stderr(), "peering-host: {message}");
    crate::logfile::record(message);
}

/// A phone's last-seen stamp did not save, so its push token may age out sooner after a restart than it should.
pub fn last_seen_unsaved() {
    log("could not save when this phone was last seen; its notifications may stop sooner after a restart");
}
