use super::*;
use crate::vectors_dir::load;
use serde_json::{json, Value};

/// Numbers compared as f64: Swift writes `1920`, serde_json writes `1920.0` for the same pixel size.
fn numbers_as_f64(value: &Value) -> Value {
    match value {
        Value::Number(number) => json!(number.as_f64()),
        Value::Array(items) => Value::Array(items.iter().map(numbers_as_f64).collect()),
        Value::Object(map) => Value::Object(map.iter().map(|(k, v)| (k.clone(), numbers_as_f64(v))).collect()),
        other => other.clone(),
    }
}

fn vector_json(name: &str) -> Value {
    let cases = load("messages.json");
    let case = cases["cases"].as_array().unwrap().iter().find(|c| c["name"] == name).unwrap();
    serde_json::from_str(case["json"].as_str().unwrap()).unwrap()
}

#[test]
fn catalog_displays_only_round_trips() {
    let original = vector_json("catalog displays only");
    let catalog: CaptureCatalog = serde_json::from_value(original.clone()).unwrap();
    let written = serde_json::to_value(&catalog).unwrap();
    assert_eq!(numbers_as_f64(&written["displays"]), numbers_as_f64(&original["displays"]));
    assert_eq!(written["applications"], json!([]));
    assert_eq!(written["windows"], json!([]));
    assert_eq!(written["installedApplications"], json!([]));
    assert!(written.get("spaceInfo").is_none());
}

#[test]
fn a_display_descriptor_writes_the_swift_keys() {
    let descriptor = CaptureSourceDescriptor::display(1, "Built-in", 1920, 1080);
    let written = serde_json::to_value(&descriptor).unwrap();
    assert_eq!(
        numbers_as_f64(&written),
        numbers_as_f64(&json!({
            "id": "display:1",
            "kind": "display",
            "title": "Built-in",
            "source": {"display": {"_0": 1}},
            "pixelSize": [1920, 1080],
            "isManagedVirtualDisplay": false,
            "isVirtualDisplay": false
        }))
    );
}

#[test]
fn stable_ids_match_the_swift_names() {
    assert_eq!(CaptureSource::Display { id: 1 }.stable_id(), "display:1");
    assert_eq!(CaptureSource::Application { pid: 42 }.stable_id(), "application:42");
    assert_eq!(CaptureSource::Window { id: 7 }.stable_id(), "window:7");
    assert_eq!(CaptureSource::Mosaic { layout: json!({}) }.stable_id(), "mosaic");
}

#[test]
fn capture_sources_use_the_underscore_zero_payload_key() {
    let text = serde_json::to_string(&CaptureSource::Application { pid: -3 }).unwrap();
    assert_eq!(text, r#"{"application":{"_0":-3}}"#);
    let parsed: CaptureSource = serde_json::from_str(r#"{"window":{"_0":7}}"#).unwrap();
    assert_eq!(parsed, CaptureSource::Window { id: 7 });
}

#[test]
fn points_clamp_to_the_unit_square() {
    let clamped = NormalizedPoint { x: -0.5, y: 1.5 }.clamped();
    assert_eq!(clamped, NormalizedPoint { x: 0.0, y: 1.0 });
    let inside = NormalizedPoint { x: 0.25, y: 0.75 };
    assert_eq!(inside.clamped(), inside);
}

#[test]
fn a_nan_point_clamps_to_the_origin() {
    let clamped = NormalizedPoint { x: f64::NAN, y: 0.5 }.clamped();
    assert_eq!(clamped, NormalizedPoint { x: 0.0, y: 0.5 });
}

#[test]
fn a_descriptor_without_optional_fields_decodes() {
    let text = r#"{"id":"window:7","kind":"window","title":"Notes","source":{"window":{"_0":7}},"pixelSize":[800,600]}"#;
    let descriptor: CaptureSourceDescriptor = serde_json::from_str(text).unwrap();
    assert_eq!(descriptor.kind, CaptureSourceKind::Window);
    assert_eq!(descriptor.subtitle, None);
    assert_eq!(descriptor.icon_png_data, None);
    assert!(!descriptor.is_managed_virtual_display);
    assert!(!descriptor.is_virtual_display);
}

#[test]
fn an_unknown_extra_key_is_ignored() {
    let text = r#"{"id":"display:1","kind":"display","title":"A","source":{"display":{"_0":1}},"pixelSize":[1,1],"futureField":{"anything":true}}"#;
    let descriptor: CaptureSourceDescriptor = serde_json::from_str(text).unwrap();
    assert_eq!(descriptor.source, CaptureSource::Display { id: 1 });
}

#[test]
fn an_icon_is_base64_under_the_swift_key_spelling() {
    let mut descriptor = CaptureSourceDescriptor::display(1, "A", 1, 1);
    descriptor.icon_png_data = Some(vec![1, 2]);
    let written = serde_json::to_value(&descriptor).unwrap();
    assert_eq!(written["iconPNGData"], "AQI=");
}

#[test]
fn a_thumbnail_is_base64_jpeg_under_the_keys_the_phone_decodes() {
    let written = thumbnail_json(240, 150, &[1, 2]);
    assert_eq!(written["width"], 240);
    assert_eq!(written["height"], 150);
    assert_eq!(written["jpegData"], "AQI=");
}

#[test]
fn the_dock_and_running_lists_are_optional_and_written_only_when_set() {
    let plain: CaptureCatalog = serde_json::from_str(r#"{"displays":[]}"#).unwrap();
    assert_eq!((plain.dock_bundle_identifiers.clone(), plain.running_bundle_identifiers.clone()), (None, None));
    let written = serde_json::to_value(&plain).unwrap();
    assert!(written.get("dockBundleIdentifiers").is_none() && written.get("runningBundleIdentifiers").is_none());

    let text = r#"{"dockBundleIdentifiers":["a.exe"],"runningBundleIdentifiers":["b.exe","c.exe"]}"#;
    let listed: CaptureCatalog = serde_json::from_str(text).unwrap();
    assert_eq!(listed.dock_bundle_identifiers, Some(vec!["a.exe".to_owned()]));
    assert_eq!(listed.running_bundle_identifiers, Some(vec!["b.exe".to_owned(), "c.exe".to_owned()]));
    let written = serde_json::to_value(&listed).unwrap();
    assert_eq!(written["runningBundleIdentifiers"], json!(["b.exe", "c.exe"]));
}

#[test]
fn a_catalog_with_no_lists_decodes_as_empty() {
    let catalog: CaptureCatalog = serde_json::from_str("{}").unwrap();
    assert_eq!(catalog, CaptureCatalog::default());
}
