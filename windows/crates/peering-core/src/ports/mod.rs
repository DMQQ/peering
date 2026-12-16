//! Traits the host core calls out through. `peering-platform` implements them per OS; `fakes` implements them for tests.

pub mod applications;
pub mod audio;
pub mod capture;
pub mod clipboard;
pub mod clock;
pub mod curtain;
pub mod encoder;
pub mod focus;
pub mod foreground;
pub mod input;
pub mod link;
pub mod recycle;
pub mod secret_store;
pub mod stream;
pub mod system;
pub mod taskbar;
pub mod thumbnails;
pub mod wallpaper;
