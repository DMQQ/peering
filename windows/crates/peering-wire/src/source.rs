//! Capture sources and the catalogue the host pushes. See docs/protocol.md section 8.

use serde::{Deserialize, Serialize};

mod catalog;
mod descriptor;
mod point;
#[cfg(test)]
mod tests;

pub use catalog::CaptureCatalog;
pub use descriptor::{CaptureSourceDescriptor, CaptureSourceKind};
pub use point::NormalizedPoint;

/// The picture of one source for the phone's grid, in the shape the phone decodes: pixel size and base64 JPEG bytes.
pub fn thumbnail_json(width: u32, height: u32, jpeg: &[u8]) -> serde_json::Value {
    use base64::engine::general_purpose::STANDARD;
    use base64::Engine;
    serde_json::json!({ "width": width, "height": height, "jpegData": STANDARD.encode(jpeg) })
}

/// What the host captures. Raw platform ids, so the wire does not depend on any OS header.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", rename_all_fields = "camelCase")]
pub enum CaptureSource {
    Display {
        #[serde(rename = "_0")]
        id: u32,
    },
    Application {
        #[serde(rename = "_0")]
        pid: i32,
    },
    Window {
        #[serde(rename = "_0")]
        id: u32,
    },
    Mosaic {
        #[serde(rename = "_0")]
        layout: serde_json::Value,
    },
}

impl CaptureSource {
    pub fn stable_id(&self) -> String {
        match self {
            Self::Display { id } => format!("display:{id}"),
            Self::Application { pid } => format!("application:{pid}"),
            Self::Window { id } => format!("window:{id}"),
            Self::Mosaic { .. } => "mosaic".to_string(),
        }
    }
}
