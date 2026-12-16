//! The wallpaper for the phone's connecting screen, as the Mac host sends it: a JPEG at most 1000 pixels on its longest side.
//! What size to ask the decoder for, how the pixels become a JPEG and how the path is read are pure and tested on any OS;
//! `wallpaper/sys.rs` asks Windows for the file and decodes it.

use jpeg_encoder::{ColorType, Encoder};

#[cfg(windows)]
mod sys;

#[cfg(windows)]
pub use sys::WindowsWallpaper;

/// The longest side sent, as on the Mac.
pub const LONGEST_SIDE: u32 = 1000;
/// What the phone reads at most is a megabyte; this stays well inside it.
const MAXIMUM_BYTES: usize = 700 * 1024;
const FIRST_QUALITY: u8 = 70;
const LOWEST_QUALITY: u8 = 30;
const QUALITY_STEP: u8 = 10;

/// The size to decode at: the longest side at most `LONGEST_SIDE`, the shape kept, never larger than the image and never zero.
pub fn fitted_size(width: u32, height: u32) -> Option<(u32, u32)> {
    if width == 0 || height == 0 {
        return None;
    }
    let longest = width.max(height);
    if longest <= LONGEST_SIDE {
        return Some((width, height));
    }
    let scale = |side: u32| ((u64::from(side) * u64::from(LONGEST_SIDE) / u64::from(longest)).max(1)) as u32;
    Some((scale(width), scale(height)))
}

/// The picture as JPEG. `bgra` is four bytes a pixel, blue first, top row first. `None` for pixels that do not match the size, a
/// picture too large for a JPEG, or one that cannot fit the budget even at the lowest quality.
pub fn jpeg_from_bgra(bgra: &[u8], width: u32, height: u32) -> Option<Vec<u8>> {
    jpeg_within(bgra, width, height, MAXIMUM_BYTES)
}

fn jpeg_within(bgra: &[u8], width: u32, height: u32, budget: usize) -> Option<Vec<u8>> {
    let (across, down) = (u16::try_from(width).ok()?, u16::try_from(height).ok()?);
    let pixels = (width as usize).checked_mul(height as usize)?;
    if pixels == 0 || bgra.len() < pixels.checked_mul(4)? {
        return None;
    }
    let rgb: Vec<u8> = bgra.chunks_exact(4).take(pixels).flat_map(|pixel| [pixel[2], pixel[1], pixel[0]]).collect();
    let mut quality = FIRST_QUALITY;
    loop {
        let mut jpeg = Vec::new();
        Encoder::new(&mut jpeg, quality).encode(&rgb, across, down, ColorType::Rgb).ok()?;
        if jpeg.len() <= budget {
            return Some(jpeg);
        }
        if quality <= LOWEST_QUALITY {
            return None;
        }
        quality = quality.saturating_sub(QUALITY_STEP).max(LOWEST_QUALITY);
    }
}

/// The path `SPI_GETDESKWALLPAPER` wrote: up to the first NUL. Empty means no picture is set (a solid colour).
pub fn path_from_wide(buffer: &[u16]) -> Option<String> {
    let end = buffer.iter().position(|unit| *unit == 0).unwrap_or(buffer.len());
    let path = String::from_utf16_lossy(&buffer[..end]);
    Some(path.trim().to_owned()).filter(|path| !path.is_empty())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn solid(width: u32, height: u32) -> Vec<u8> {
        [10u8, 20, 30, 255].repeat((width * height) as usize)
    }

    #[test]
    fn a_large_wallpaper_is_decoded_at_a_thousand_pixels_on_its_longest_side() {
        assert_eq!(fitted_size(3840, 2160), Some((1000, 562)));
        assert_eq!(fitted_size(1080, 2400), Some((450, 1000)));
    }

    #[test]
    fn a_small_wallpaper_is_not_enlarged_and_a_sliver_keeps_a_row() {
        assert_eq!(fitted_size(800, 600), Some((800, 600)));
        assert_eq!(fitted_size(20_000, 1), Some((1000, 1)));
        assert_eq!(fitted_size(0, 600), None);
    }

    #[test]
    fn pixels_become_a_jpeg() {
        let jpeg = jpeg_from_bgra(&solid(64, 48), 64, 48).expect("a picture");
        assert_eq!(&jpeg[..2], &[0xFF, 0xD8]);
        assert!(jpeg.len() < MAXIMUM_BYTES);
    }

    #[test]
    fn pixels_that_do_not_match_the_size_give_no_picture() {
        assert!(jpeg_from_bgra(&solid(4, 4), 8, 8).is_none());
        assert!(jpeg_from_bgra(&[], 0, 0).is_none());
        assert!(jpeg_from_bgra(&solid(2, 2), 70_000, 1).is_none());
    }

    #[test]
    fn noise_that_cannot_fit_the_budget_is_dropped_rather_than_sent_oversize() {
        let mut state = 99u32;
        let pixels: Vec<u8> = (0..64 * 64 * 4)
            .map(|_| {
                state = state.wrapping_mul(1_664_525).wrapping_add(1_013_904_223);
                (state >> 24) as u8
            })
            .collect();
        assert!(jpeg_within(&pixels, 64, 64, 1000).is_none());
        assert!(jpeg_within(&pixels, 64, 64, 1_000_000).is_some());
    }

    #[test]
    fn the_path_stops_at_the_first_nul_and_nothing_set_is_no_path() {
        let wide = |text: &str| -> Vec<u16> { text.encode_utf16().collect() };
        let mut buffer = wide("C:\\Users\\me\\wall.jpg");
        buffer.extend([0, u16::from(b'x')]);
        assert_eq!(path_from_wide(&buffer).as_deref(), Some("C:\\Users\\me\\wall.jpg"));
        assert_eq!(path_from_wide(&[0, 0]), None);
        assert_eq!(path_from_wide(&[]), None);
    }
}
