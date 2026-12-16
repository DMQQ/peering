//! The programs running in the user's session, through the process table, and ending one by id. Which programs may be ended
//! is decided in `peering_core::application_quit`; this only reads and ends. `applications/sys.rs` calls the operating system.

#[cfg(windows)]
mod sys;

#[cfg(windows)]
pub use sys::WindowsApplications;

/// A process table entry's file name as the phone names the program: lower case, ending at the first NUL.
pub fn program_from_wide(file_name: &[u16]) -> String {
    let end = file_name.iter().position(|unit| *unit == 0).unwrap_or(file_name.len());
    String::from_utf16_lossy(&file_name[..end]).to_lowercase()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn wide(text: &str) -> Vec<u16> {
        text.encode_utf16().collect()
    }

    #[test]
    fn the_name_stops_at_the_first_nul_and_is_lower_case() {
        let mut buffer = wide("Notepad.EXE");
        buffer.extend([0, u16::from(b'x'), 0]);
        assert_eq!(program_from_wide(&buffer), "notepad.exe");
    }

    #[test]
    fn a_name_that_fills_the_buffer_is_read_whole() {
        assert_eq!(program_from_wide(&wide("A.exe")), "a.exe");
        assert_eq!(program_from_wide(&[]), "");
    }
}
