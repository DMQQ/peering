//! Reads the foreground window and the program that owns it. Unverified: written against the `windows` 0.58 API and not run
//! on Windows.

use peering_core::ports::foreground::{ForegroundSource, ForegroundWindow};
use windows::Win32::System::Threading::GetCurrentProcessId;
use windows::Win32::UI::WindowsAndMessaging::{GetForegroundWindow, GetWindowThreadProcessId};

use super::foreground_window;
use crate::window_list::{program_of, title_of};

#[derive(Debug, Default)]
pub struct WindowsForeground;

impl ForegroundSource for WindowsForeground {
    fn window(&self) -> Option<ForegroundWindow> {
        // SAFETY: plain queries on a window handle, which at worst stopped naming a window since it was read. A null handle
        // (no foreground window, as during a switch) is checked before any other call is made with it.
        unsafe {
            let window = GetForegroundWindow();
            if window.0.is_null() {
                return None;
            }
            let mut process_id = 0u32;
            GetWindowThreadProcessId(window, Some(&mut process_id));
            if process_id == 0 {
                return None;
            }
            Some(foreground_window(&program_of(process_id), &title_of(window), process_id == GetCurrentProcessId()))
        }
    }
}
