use serde::{Deserialize, Serialize};

use super::CaptureSourceDescriptor;

/// Every list may be absent on input. All four lists are always written, so an empty list is `[]`.
#[derive(Debug, Clone, PartialEq, Default, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct CaptureCatalog {
    #[serde(default)]
    pub displays: Vec<CaptureSourceDescriptor>,
    #[serde(default)]
    pub applications: Vec<CaptureSourceDescriptor>,
    #[serde(default)]
    pub windows: Vec<CaptureSourceDescriptor>,
    #[serde(default)]
    pub installed_applications: Vec<serde_json::Value>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub space_info: Option<serde_json::Value>,
    /// The identifiers of the apps the host's dock or taskbar has pinned, in its order. Absent from a host that cannot read them.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub dock_bundle_identifiers: Option<Vec<String>>,
    /// Every regular app the host is running, window or not: `applications` lists only those with something on screen.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub running_bundle_identifiers: Option<Vec<String>>,
}
