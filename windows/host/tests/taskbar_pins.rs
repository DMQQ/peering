//! The programs pinned to the taskbar reach the phone as the dock list, in pin order, and a host with none sends no list.

mod support;

use std::sync::Arc;

use peering_core::fakes::taskbar::FixedTaskbarPins;
use peering_core::ports::taskbar::PinnedShortcut;
use peering_wire::framing::MessageKind;
use peering_wire::source::CaptureCatalog;
use peering_host::runtime::HostExtras;
use support::*;

fn pin(name: &str, pinned_at: u64, target: &str) -> PinnedShortcut {
    PinnedShortcut { file_name: name.to_owned(), pinned_at, target: Some(target.to_owned()) }
}

#[test]
fn the_catalogue_lists_the_taskbar_pins_oldest_first() {
    run(async {
        let pins = vec![pin("Code.lnk", 20, r"C:\Apps\Code.exe"), pin("Edge.lnk", 10, r"C:\Apps\msedge.exe"), pin("Folder.lnk", 5, r"C:\Users\me")];
        let harness = harness_with_extras(HostExtras { taskbar: Arc::new(FixedTaskbarPins(pins)), ..Default::default() });
        let mut phone = paired_phone(&harness.runtime).await;
        let catalogue: CaptureCatalog = decode_json(&phone.next_of(MessageKind::Catalog).await);
        assert_eq!(catalogue.dock_bundle_identifiers, Some(vec!["msedge.exe".to_owned(), "code.exe".to_owned()]));
    });
}

#[test]
fn a_host_that_cannot_read_its_taskbar_sends_no_dock_list() {
    run(async {
        let harness = harness();
        let mut phone = paired_phone(&harness.runtime).await;
        let catalogue: CaptureCatalog = decode_json(&phone.next_of(MessageKind::Catalog).await);
        assert_eq!(catalogue.dock_bundle_identifiers, None);
    });
}
