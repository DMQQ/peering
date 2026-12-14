//! What the host sends the phone about the desktop beside the picture: the frontmost application, and a file someone sent.
//! Mirrors `apple/RemoteCore/Sources/RemoteCore/FrontmostApp.swift` and `FileOffer.swift`, key for key.

use serde::{Deserialize, Serialize};

use crate::framing::{Frame, MessageKind};

/// The frontmost application changed. Sent only to a client that set `supports_frontmost_app`.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct FrontmostApp {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub name: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub bundle_identifier: Option<String>,
    /// Private to the person: never logged.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub window_title: Option<String>,
}

/// A file or folder someone on this PC sent to the phone. The phone fetches it with the downloads it already makes from the
/// Files screen, by `path`, so the offer carries only what the phone shows before the person accepts. Sent only to a client
/// that set `accepts_file_offers`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct FileOffer {
    /// A UUID, uppercase as Swift writes it.
    pub id: String,
    pub name: String,
    /// Absolute, on this PC.
    pub path: String,
    /// Absent for a folder: its size is known only once it has been zipped.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub byte_count: Option<i64>,
    pub is_folder: bool,
}

impl FileOffer {
    pub fn frame(&self) -> Option<Frame> {
        serde_json::to_vec(self).ok().map(|payload| Frame::new(MessageKind::FileOffer, payload))
    }
}

impl FrontmostApp {
    pub fn frame(&self) -> Option<Frame> {
        serde_json::to_vec(self).ok().map(|payload| Frame::new(MessageKind::FrontmostApp, payload))
    }
}

/// The wallpaper as the frame the phone expects: the raw JPEG bytes.
pub fn wallpaper_frame(jpeg: Vec<u8>) -> Frame {
    Frame::new(MessageKind::Wallpaper, jpeg)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_file_offer_uses_the_keys_the_phone_decodes() {
        let offer = FileOffer {
            id: "0F6B2C1E-8D4A-4B7E-9C3D-1A2B3C4D5E6F".into(),
            name: "report.pdf".into(),
            path: r"C:\Users\me\report.pdf".into(),
            byte_count: Some(2048),
            is_folder: false,
        };
        let json: serde_json::Value = serde_json::from_slice(&offer.frame().expect("encodes").payload).unwrap();
        assert_eq!(json["id"], "0F6B2C1E-8D4A-4B7E-9C3D-1A2B3C4D5E6F");
        assert_eq!(json["byteCount"], 2048);
        assert_eq!(json["isFolder"], false);
        assert_eq!(offer.frame().unwrap().kind, MessageKind::FileOffer);
    }

    #[test]
    fn a_folder_offer_leaves_its_size_out_as_swift_does_for_nil() {
        let offer = FileOffer { id: "A".into(), name: "photos".into(), path: "C:/photos".into(), byte_count: None, is_folder: true };
        let json: serde_json::Value = serde_json::from_slice(&offer.frame().unwrap().payload).unwrap();
        assert!(json.get("byteCount").is_none());
        assert_eq!(json["isFolder"], true);
    }

    #[test]
    fn an_offer_the_phone_encoded_decodes_here() {
        let text = r#"{"id":"1B2C","name":"x","path":"/a","isFolder":true}"#;
        let offer: FileOffer = serde_json::from_str(text).unwrap();
        assert_eq!(offer.byte_count, None);
        assert!(offer.is_folder);
    }

    #[test]
    fn the_frontmost_application_keeps_only_what_is_known() {
        let app = FrontmostApp { name: Some("Notepad".into()), bundle_identifier: None, window_title: None };
        let json: serde_json::Value = serde_json::from_slice(&app.frame().unwrap().payload).unwrap();
        assert_eq!(json["name"], "Notepad");
        assert!(json.get("bundleIdentifier").is_none() && json.get("windowTitle").is_none());
        assert_eq!(serde_json::from_value::<FrontmostApp>(json).unwrap(), app);
    }

    #[test]
    fn the_wallpaper_frame_carries_the_jpeg_bytes_untouched() {
        let frame = wallpaper_frame(vec![0xFF, 0xD8, 0xFF]);
        assert_eq!((frame.kind, frame.payload), (MessageKind::Wallpaper, vec![0xFF, 0xD8, 0xFF]));
    }
}
