//! Launches of the host that were turned away because it is already running: they show the window or send what Send to left.
//! Windows only, like `app`.

use std::sync::Arc;
use std::thread;

use peering_platform::dpapi::default_directory;
use peering_platform::single_instance::{Guard, Request};

use super::window_control::WindowControl;
use crate::runtime::{HostHandle, RuntimeCommand};
use crate::send_to;

/// Answers each launch that is turned away, for as long as the app runs: it shows the window, or sends what Explorer's Send to
/// left in the spool folder.
pub(super) fn watch_launch_requests(instance: &Arc<Guard>, window: &WindowControl, handle: &HostHandle) {
    let instance = Arc::clone(instance);
    let window = window.clone();
    let handle = handle.clone();
    let started = thread::Builder::new().name("launch-requests".to_owned()).spawn(move || {
        while let Some(request) = instance.wait_for_request() {
            match request {
                Request::ShowWindow => window.show(),
                Request::SendFiles => send_spooled_requests(&handle),
            }
        }
    });
    if let Err(error) = started {
        crate::logfile::record(&format!("could not watch for a second launch: {error}"));
    }
}

fn send_spooled_requests(handle: &HostHandle) {
    let Some(spool) = default_directory().map(|directory| directory.join(send_to::SPOOL_FOLDER)) else {
        return;
    };
    for paths in send_to::take_requests(&spool) {
        handle.send(RuntimeCommand::SendFiles(paths));
    }
}
