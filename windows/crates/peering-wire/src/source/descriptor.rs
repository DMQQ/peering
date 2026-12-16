use crate::swift_enum::base64_bytes_option;
use serde::{Deserialize, Serialize};

use super::CaptureSource;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum CaptureSourceKind {
    Display,
    Application,
    Window,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct CaptureSourceDescriptor {
    pub id: String,
    pub kind: CaptureSourceKind,
    pub title: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub subtitle: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub bundle_identifier: Option<String>,
    #[serde(
        default,
        rename = "iconPNGData",
        skip_serializing_if = "Option::is_none",
        with = "base64_bytes_option"
    )]
    pub icon_png_data: Option<Vec<u8>>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub thumbnail: Option<serde_json::Value>,
    pub source: CaptureSource,
    /// Real pixels, not points.
    pub pixel_size: [f64; 2],
    #[serde(default)]
    pub is_managed_virtual_display: bool,
    #[serde(default)]
    pub is_virtual_display: bool,
}

impl CaptureSourceDescriptor {
    pub fn display(id: u32, title: &str, width: u32, height: u32) -> Self {
        let source = CaptureSource::Display { id };
        Self {
            id: source.stable_id(),
            kind: CaptureSourceKind::Display,
            title: title.to_string(),
            subtitle: None,
            bundle_identifier: None,
            icon_png_data: None,
            thumbnail: None,
            source,
            pixel_size: [f64::from(width), f64::from(height)],
            is_managed_virtual_display: false,
            is_virtual_display: false,
        }
    }
}

impl CaptureSourceDescriptor {
    /// A window: its title, the program it belongs to as the subtitle, and its size in pixels.
    pub fn window(id: u32, title: &str, application: &str, width: u32, height: u32) -> Self {
        let source = CaptureSource::Window { id };
        Self {
            id: source.stable_id(),
            kind: CaptureSourceKind::Window,
            title: title.to_string(),
            subtitle: Some(application.to_string()).filter(|name| !name.is_empty()),
            bundle_identifier: None,
            icon_png_data: None,
            thumbnail: None,
            source,
            pixel_size: [f64::from(width), f64::from(height)],
            is_managed_virtual_display: false,
            is_virtual_display: false,
        }
    }
}
