//! Reads the wallpaper file and decodes it with the Windows Imaging Component. Unverified: written against the `windows` 0.58 API
//! and not run on Windows.

use peering_core::ports::wallpaper::WallpaperSource;
use windows::core::PCWSTR;
use windows::Win32::Foundation::GENERIC_READ;
use windows::Win32::Graphics::Imaging::{
    CLSID_WICImagingFactory, GUID_WICPixelFormat32bppBGRA, IWICImagingFactory, WICBitmapDitherTypeNone, WICBitmapInterpolationModeFant,
    WICBitmapPaletteTypeCustom, WICDecodeMetadataCacheOnDemand,
};
use windows::Win32::System::Com::{CoCreateInstance, CoInitializeEx, CoUninitialize, CLSCTX_INPROC_SERVER, COINIT_MULTITHREADED};
use windows::Win32::UI::WindowsAndMessaging::{SystemParametersInfoW, SPI_GETDESKWALLPAPER, SYSTEM_PARAMETERS_INFO_UPDATE_FLAGS};

use super::{fitted_size, jpeg_from_bgra, path_from_wide};

/// A wallpaper that is a picture file. A slideshow or a solid colour has none, and is not sent.
#[derive(Debug, Default)]
pub struct WindowsWallpaper;

impl WallpaperSource for WindowsWallpaper {
    fn jpeg(&self) -> Option<Vec<u8>> {
        let path = wallpaper_path()?;
        // SAFETY: COM is initialised on this thread for the decode and released after it; nothing outlives the call.
        unsafe {
            let initialised = CoInitializeEx(None, COINIT_MULTITHREADED).is_ok();
            let decoded = decode(&path);
            if initialised {
                CoUninitialize();
            }
            let (pixels, width, height) = decoded?;
            jpeg_from_bgra(&pixels, width, height)
        }
    }
}

fn wallpaper_path() -> Option<String> {
    let mut buffer = [0u16; 520];
    // SAFETY: the buffer is as long as the length passed with it, in units, and the call only writes inside it.
    unsafe {
        SystemParametersInfoW(SPI_GETDESKWALLPAPER, buffer.len() as u32, Some(buffer.as_mut_ptr().cast()), SYSTEM_PARAMETERS_INFO_UPDATE_FLAGS(0)).ok()?;
    }
    path_from_wide(&buffer)
}

/// The picture at `fitted_size`, as BGRA, top row first.
///
/// # Safety
/// COM must be initialised on the calling thread.
unsafe fn decode(path: &str) -> Option<(Vec<u8>, u32, u32)> {
    let factory: IWICImagingFactory = CoCreateInstance(&CLSID_WICImagingFactory, None, CLSCTX_INPROC_SERVER).ok()?;
    let wide: Vec<u16> = path.encode_utf16().chain([0]).collect();
    let decoder = factory.CreateDecoderFromFilename(PCWSTR(wide.as_ptr()), None, GENERIC_READ, WICDecodeMetadataCacheOnDemand).ok()?;
    let frame = decoder.GetFrame(0).ok()?;
    let (mut width, mut height) = (0u32, 0u32);
    frame.GetSize(&mut width, &mut height).ok()?;
    let (across, down) = fitted_size(width, height)?;
    let scaler = factory.CreateBitmapScaler().ok()?;
    scaler.Initialize(&frame, across, down, WICBitmapInterpolationModeFant).ok()?;
    let converter = factory.CreateFormatConverter().ok()?;
    converter.Initialize(&scaler, &GUID_WICPixelFormat32bppBGRA, WICBitmapDitherTypeNone, None, 0.0, WICBitmapPaletteTypeCustom).ok()?;
    let mut pixels = vec![0u8; across as usize * down as usize * 4];
    converter.CopyPixels(std::ptr::null(), across * 4, &mut pixels).ok()?;
    Some((pixels, across, down))
}
