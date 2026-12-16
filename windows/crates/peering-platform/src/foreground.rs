//! The window in front, read for the phone's frontmost application. How a window becomes the reading is pure and tested on any
//! OS; `foreground/sys.rs` asks the operating system.

use peering_core::ports::foreground::ForegroundWindow;

use crate::window_list::{application_name, program_file_name};

#[cfg(windows)]
mod sys;

#[cfg(windows)]
pub use sys::WindowsForeground;

/// The reading for a window whose program is at `program_path` (empty when the system would not say, as it will not for an
/// elevated program). The name is the file's name with a capital, as the window list names it, and the identifier the file name
/// in lower case, which is what the phone uses to quit a program.
pub fn foreground_window(program_path: &str, title: &str, own_program: bool) -> ForegroundWindow {
    ForegroundWindow {
        application: application_name(program_path),
        program: program_file_name(program_path),
        title: title.trim().to_owned(),
        own_program,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_program_is_named_as_the_window_list_names_it() {
        let reading = foreground_window("C:\\Windows\\System32\\Notepad.EXE", " notes.txt - Notepad ", false);
        assert_eq!(reading.application, "Notepad");
        assert_eq!(reading.program, "notepad.exe");
        assert_eq!(reading.title, "notes.txt - Notepad");
        assert!(!reading.own_program);
    }

    #[test]
    fn a_program_the_system_would_not_name_leaves_the_names_empty() {
        let reading = foreground_window("", "User Account Control", false);
        assert_eq!((reading.application.as_str(), reading.program.as_str()), ("", ""));
        assert_eq!(reading.title, "User Account Control");
    }

    #[test]
    fn the_hosts_own_window_is_marked() {
        assert!(foreground_window("C:\\Apps\\peering-host.exe", "Peering", true).own_program);
    }
}
