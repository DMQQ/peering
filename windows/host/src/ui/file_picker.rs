//! The Windows file chooser for "Send a file to the phone". Windows only, and unverified: written against windows 0.58 and not
//! compiled or run on Windows. Files only: the common dialog cannot choose a folder.

use std::path::PathBuf;

use windows::core::PWSTR;
use windows::Win32::UI::Controls::Dialogs::{GetOpenFileNameW, OFN_ALLOWMULTISELECT, OFN_EXPLORER, OFN_FILEMUSTEXIST, OFN_NOCHANGEDIR, OPENFILENAMEW};

use super::picked::paths_from_buffer;

/// Room for a long multiple selection; the dialog fails and chooses nothing if the names do not fit.
const BUFFER_UNITS: usize = 32 * 1024;

/// Blocks until the person chooses or cancels, and returns what they chose.
pub fn choose_files() -> Vec<PathBuf> {
    let mut buffer = vec![0u16; BUFFER_UNITS];
    let mut request = OPENFILENAMEW {
        lStructSize: std::mem::size_of::<OPENFILENAMEW>() as u32,
        lpstrFile: PWSTR(buffer.as_mut_ptr()),
        nMaxFile: BUFFER_UNITS as u32,
        Flags: OFN_ALLOWMULTISELECT | OFN_EXPLORER | OFN_FILEMUSTEXIST | OFN_NOCHANGEDIR,
        ..Default::default()
    };
    // SAFETY: `request` and the buffer it points at outlive the call, and the buffer is `nMaxFile` units long.
    let chosen = unsafe { GetOpenFileNameW(&mut request) };
    if chosen.as_bool() { paths_from_buffer(&buffer) } else { Vec::new() }
}
