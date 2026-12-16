//! How the displays, windows and programs become one catalogue that fits the control-frame budget.

use peering_wire::frame_budget::{longest_prefix, CONTROL_LIST_BUDGET};
use peering_wire::source::{CaptureCatalog, CaptureSourceDescriptor};

use crate::ports::capture::{DisplayInfo, WindowInfo};

/// "Display 1 (primary)" for the first display, "Display 2" for the next. The ordinal is the display's position
/// in the catalogue, not its platform id, so the phone's labels stay 1..n whatever the host's ids are.
pub fn display_title(ordinal: usize, is_primary: bool) -> String {
    if is_primary {
        format!("Display {ordinal} (primary)")
    } else {
        format!("Display {ordinal}")
    }
}

/// Primary first, then by id, so the ordinals in the titles do not move when the displays are listed in another order.
/// `pinned` is the taskbar's programs in order; it is left out of the catalogue when empty.
pub(super) fn build_catalog(displays: &[DisplayInfo], windows: &[WindowInfo], pinned: &[String]) -> CaptureCatalog {
    let mut ordered: Vec<&DisplayInfo> = displays.iter().collect();
    ordered.sort_by_key(|display| (!display.is_primary, display.id));
    let descriptors: Vec<CaptureSourceDescriptor> = ordered
        .iter()
        .enumerate()
        .map(|(index, display)| {
            let title = display_title(index + 1, display.is_primary);
            CaptureSourceDescriptor::display(display.id, &title, display.pixel_width, display.pixel_height)
        })
        .collect();
    let (displays, _) = longest_prefix(descriptors, CONTROL_LIST_BUDGET);
    let running = running_programs(windows);
    let used: usize = [serde_json::to_vec(&displays), serde_json::to_vec(&running), serde_json::to_vec(pinned)].iter().map(|encoded| encoded.as_ref().map_or(0, Vec::len)).sum();
    let (windows, _) = longest_prefix(window_descriptors(windows), CONTROL_LIST_BUDGET.saturating_sub(used));
    CaptureCatalog {
        displays,
        windows,
        running_bundle_identifiers: Some(running).filter(|programs| !programs.is_empty()),
        dock_bundle_identifiers: Some(pinned.to_vec()).filter(|programs| !programs.is_empty()),
        ..CaptureCatalog::default()
    }
}

/// The most programs named as running; a desktop with more windows than this still lists them all, only the names stop.
const MAXIMUM_RUNNING_PROGRAMS: usize = 100;

/// The programs that have a window to offer, by file name. A program with no capturable window (minimised, or living in the
/// tray) is not named: Windows has no cheap list of "running apps" the way the Mac does, so this is a subset, never a guess.
/// Names the phone sends back to `quitApplication`.
fn running_programs(windows: &[WindowInfo]) -> Vec<String> {
    let mut programs: Vec<String> = windows.iter().map(|window| window.program.clone()).filter(|program| !program.is_empty()).collect();
    programs.sort();
    programs.dedup();
    programs.truncate(MAXIMUM_RUNNING_PROGRAMS);
    programs
}

/// By program and then title, ignoring case, so a window's place does not move when the list is read in another order.
fn window_descriptors(windows: &[WindowInfo]) -> Vec<CaptureSourceDescriptor> {
    let mut ordered: Vec<&WindowInfo> = windows.iter().collect();
    ordered.sort_by_key(|window| (window.application.to_lowercase(), window.title.to_lowercase(), window.id));
    ordered
        .into_iter()
        .map(|window| CaptureSourceDescriptor::window(window.id, &window.title, &window.application, window.pixel_width, window.pixel_height))
        .collect()
}
