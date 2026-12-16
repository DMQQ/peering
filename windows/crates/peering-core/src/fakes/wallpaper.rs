//! A wallpaper source that gives the bytes a test chose.

use crate::ports::wallpaper::WallpaperSource;

pub struct FixedWallpaper(pub Option<Vec<u8>>);

impl WallpaperSource for FixedWallpaper {
    fn jpeg(&self) -> Option<Vec<u8>> {
        self.0.clone()
    }
}
