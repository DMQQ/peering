use super::build::build_catalog;
use super::*;

fn display(id: u32, is_primary: bool, width: u32) -> DisplayInfo {
    DisplayInfo {
        id,
        name: format!("Display {id}"),
        pixel_width: width,
        pixel_height: 1080,
        origin_x: 0,
        origin_y: 0,
        scale: 2.0,
        is_primary,
    }
}

fn titles(catalog: &CaptureCatalog) -> Vec<&str> {
    catalog.displays.iter().map(|descriptor| descriptor.title.as_str()).collect()
}

#[test]
fn the_catalogue_frame_stays_under_the_64_kib_rule_however_many_displays_there_are() {
    let displays: Vec<DisplayInfo> = (0..1_000).map(|id| display(id, id == 0, 1920)).collect();
    let catalog = build_catalog(&displays, &[], &[]);
    assert!(catalog.displays.len() < 1_000);
    assert!(serde_json::to_vec(&catalog).expect("a catalogue serialises").len() < 64 * 1024);
}

fn window(id: u32, application: &str, title: &str) -> WindowInfo {
    WindowInfo {
        id,
        title: title.to_owned(),
        application: application.to_owned(),
        program: format!("{}.exe", application.to_lowercase()),
        pixel_width: 800,
        pixel_height: 600,
        origin_x: 0,
        origin_y: 0,
        scale: 1.0,
    }
}

#[test]
fn windows_are_listed_by_program_and_then_title() {
    let mut service = CatalogueService::new();
    let windows = [window(3, "Notepad", "b.txt"), window(9, "Edge", "News"), window(4, "notepad", "A.txt")];
    let catalog = service.update_with_windows(&[display(1, true, 1920)], &windows).unwrap();
    let listed: Vec<&str> = catalog.windows.iter().map(|descriptor| descriptor.title.as_str()).collect();
    assert_eq!(listed, ["News", "A.txt", "b.txt"]);
    assert_eq!(catalog.windows[0].id, "window:9");
    assert_eq!(catalog.windows[0].subtitle.as_deref(), Some("Edge"));
    assert_eq!(catalog.windows[0].pixel_size, [800.0, 600.0]);
}

#[test]
fn the_programs_with_a_window_are_named_once_each_as_running() {
    let mut service = CatalogueService::new();
    let windows = [window(3, "Notepad", "b.txt"), window(9, "Edge", "News"), window(4, "Notepad", "A.txt")];
    let catalog = service.update_with_windows(&[display(1, true, 1920)], &windows).unwrap();
    assert_eq!(catalog.running_bundle_identifiers, Some(vec!["edge.exe".to_owned(), "notepad.exe".to_owned()]));
    assert_eq!(catalog.dock_bundle_identifiers, None);
}

#[test]
fn the_taskbar_programs_are_the_dock_list_in_their_order_and_left_out_when_there_are_none() {
    let mut service = CatalogueService::new();
    let displays = [display(1, true, 1920)];
    service.set_pinned_programs(vec!["chrome.exe".to_owned(), "code.exe".to_owned()]);
    let catalog = service.update_with_windows(&displays, &[]).unwrap();
    assert_eq!(catalog.dock_bundle_identifiers, Some(vec!["chrome.exe".to_owned(), "code.exe".to_owned()]));
    service.set_pinned_programs(Vec::new());
    assert_eq!(service.update_with_windows(&displays, &[]).unwrap().dock_bundle_identifiers, None);
}

#[test]
fn a_pin_added_to_the_taskbar_is_a_catalogue_change() {
    let mut service = CatalogueService::new();
    let displays = [display(1, true, 1920)];
    service.update_with_windows(&displays, &[]);
    assert_eq!(service.update_with_windows(&displays, &[]), None);
    service.set_pinned_programs(vec!["chrome.exe".to_owned()]);
    assert!(service.update_with_windows(&displays, &[]).is_some());
}

#[test]
fn with_no_window_to_offer_the_running_list_is_left_out_not_sent_empty() {
    let mut service = CatalogueService::new();
    let catalog = service.update_with_windows(&[display(1, true, 1920)], &[]).unwrap();
    assert_eq!(catalog.running_bundle_identifiers, None);
}

#[test]
fn a_program_starting_or_stopping_is_a_catalogue_change() {
    let mut service = CatalogueService::new();
    let displays = [display(1, true, 1920)];
    service.update_with_windows(&displays, &[window(1, "Edge", "News"), window(2, "Notepad", "x")]);
    assert!(service.update_with_windows(&displays, &[window(1, "Edge", "News")]).is_some());
}

#[test]
fn a_window_that_appears_or_is_renamed_is_a_change() {
    let mut service = CatalogueService::new();
    let displays = [display(1, true, 1920)];
    service.update_with_windows(&displays, &[window(1, "Edge", "News")]);
    assert_eq!(service.update_with_windows(&displays, &[window(1, "Edge", "News")]), None);
    assert!(service.update_with_windows(&displays, &[window(1, "Edge", "Weather")]).is_some());
    assert!(service.update_with_windows(&displays, &[window(1, "Edge", "Weather"), window(2, "Notepad", "x")]).is_some());
}

#[test]
fn the_catalogue_with_windows_stays_under_the_64_kib_rule() {
    let displays = [display(1, true, 1920)];
    let windows: Vec<WindowInfo> = (0..2_000).map(|id| window(id, "Program", &format!("A window with a long title number {id}"))).collect();
    let catalog = build_catalog(&displays, &windows, &[]);
    assert!(!catalog.windows.is_empty() && catalog.windows.len() < 2_000);
    assert!(serde_json::to_vec(&catalog).expect("a catalogue serialises").len() < 64 * 1024);
}

#[test]
fn without_windows_the_window_list_is_empty() {
    let mut service = CatalogueService::new();
    let catalog = service.update(&[display(1, true, 1920)]).unwrap();
    assert!(catalog.windows.is_empty());
}

#[test]
fn the_primary_display_is_titled_first_and_marked() {
    assert_eq!(display_title(1, true), "Display 1 (primary)");
    assert_eq!(display_title(2, false), "Display 2");
}

#[test]
fn the_primary_display_is_listed_first_whatever_the_input_order() {
    let mut service = CatalogueService::new();
    let catalog = service.update(&[display(7, false, 1920), display(3, true, 2560)]).unwrap();
    assert_eq!(titles(&catalog), ["Display 1 (primary)", "Display 2"]);
    assert_eq!(catalog.displays[0].source, peering_wire::source::CaptureSource::Display { id: 3 });
}

#[test]
fn descriptors_carry_the_pixel_size_not_the_points() {
    let mut service = CatalogueService::new();
    let catalog = service.update(&[display(1, true, 3024)]).unwrap();
    assert_eq!(catalog.displays[0].pixel_size, [3024.0, 1080.0]);
    assert_eq!(catalog.displays[0].id, "display:1");
}

#[test]
fn the_first_update_always_yields_a_catalogue() {
    let mut service = CatalogueService::new();
    assert!(service.current().is_none());
    assert!(service.update(&[]).is_some());
    assert!(service.current().is_some());
}

#[test]
fn an_unchanged_set_of_displays_yields_nothing() {
    let mut service = CatalogueService::new();
    service.update(&[display(1, true, 1920)]);
    assert_eq!(service.update(&[display(1, true, 1920)]), None);
}

#[test]
fn a_reordered_but_identical_set_is_not_a_change() {
    let mut service = CatalogueService::new();
    service.update(&[display(1, true, 1920), display(2, false, 1280)]);
    assert_eq!(service.update(&[display(2, false, 1280), display(1, true, 1920)]), None);
}

#[test]
fn a_display_added_or_resized_is_a_change() {
    let mut service = CatalogueService::new();
    service.update(&[display(1, true, 1920)]);
    assert!(service.update(&[display(1, true, 1920), display(2, false, 1280)]).is_some());
    assert!(service.update(&[display(1, true, 2560), display(2, false, 1280)]).is_some());
}

#[test]
fn a_session_that_has_not_received_the_catalogue_gets_it() {
    let mut service = CatalogueService::new();
    let catalog = service.update(&[display(1, true, 1920)]).unwrap();
    let mut sessions = SessionCatalogue::new();
    assert_eq!(sessions.due(&"first", &catalog), Some(catalog.clone()));
}

#[test]
fn a_session_is_not_sent_the_same_catalogue_twice() {
    let mut service = CatalogueService::new();
    let catalog = service.update(&[display(1, true, 1920)]).unwrap();
    let mut sessions = SessionCatalogue::new();
    sessions.due(&"first", &catalog);
    assert_eq!(sessions.due(&"first", &catalog), None);
}

#[test]
fn a_later_session_still_gets_the_catalogue_after_an_earlier_one_did() {
    let mut service = CatalogueService::new();
    let catalog = service.update(&[display(1, true, 1920)]).unwrap();
    let mut sessions = SessionCatalogue::new();
    sessions.due(&"first", &catalog);
    assert_eq!(sessions.due(&"second", &catalog), Some(catalog.clone()));
}

#[test]
fn a_changed_catalogue_is_sent_to_a_session_that_held_the_old_one() {
    let mut service = CatalogueService::new();
    let before = service.update(&[display(1, true, 1920)]).unwrap();
    let after = service.update(&[display(1, true, 2560)]).unwrap();
    let mut sessions = SessionCatalogue::new();
    sessions.due(&"first", &before);
    assert_eq!(sessions.due(&"first", &after), Some(after.clone()));
}

#[test]
fn a_forgotten_session_is_sent_the_catalogue_again() {
    let mut service = CatalogueService::new();
    let catalog = service.update(&[display(1, true, 1920)]).unwrap();
    let mut sessions = SessionCatalogue::new();
    sessions.due(&"first", &catalog);
    sessions.forget(&"first");
    assert_eq!(sessions.due(&"first", &catalog), Some(catalog.clone()));
}

#[test]
fn a_new_picture_changes_the_catalogue_and_the_same_picture_does_not() {
    let mut service = CatalogueService::new();
    let displays = [display(1, true, 1920)];
    let windows = [window(7, "Notepad", "notes.txt")];
    assert!(service.update_with_windows(&displays, &windows).is_some());
    assert!(service.update_with_windows(&displays, &windows).is_none());

    let picture = serde_json::json!({ "width": 240, "height": 150, "jpegData": "AQI=" });
    assert!(service.set_picture("window:7", picture.clone()));
    assert!(!service.set_picture("window:7", picture.clone()));
    let changed = service.update_with_windows(&displays, &windows).expect("the picture changes the catalogue");
    assert_eq!(changed.windows[0].thumbnail, Some(picture));
    assert_eq!(changed.displays[0].thumbnail, None);
}

#[test]
fn the_picture_of_a_window_that_is_gone_is_dropped() {
    let mut service = CatalogueService::new();
    let picture = serde_json::json!({ "width": 1, "height": 1, "jpegData": "AQI=" });
    service.set_picture("window:7", picture.clone());
    service.keep_pictures_of(&std::collections::HashSet::new());
    assert!(service.set_picture("window:7", picture));
}
