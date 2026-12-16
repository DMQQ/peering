//! The desktop wallpaper, small, for the phone's connecting screen. Slow to read, so it is called off the thread that serves phones.

pub trait WallpaperSource: Send + Sync {
    /// The wallpaper as JPEG bytes, or `None` for one that is not a still image (a solid colour, a slideshow with no file yet)
    /// or that cannot be read.
    fn jpeg(&self) -> Option<Vec<u8>>;
}

/// A host that cannot read its wallpaper. A phone is sent none and shows its own opening screen.
#[derive(Debug, Default)]
pub struct NoWallpaper;

impl WallpaperSource for NoWallpaper {
    fn jpeg(&self) -> Option<Vec<u8>> {
        None
    }
}
