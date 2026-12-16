//! The programs pinned to the taskbar, for the phone's dock. Explorer keeps each pin as a `.lnk` shortcut in the user's
//! profile; this reads that folder with plain file access and no Windows call, so it is tested on any OS. The pin order lives in
//! an undocumented registry value, so `peering_core::taskbar_pins` orders by the shortcuts' write times instead.

mod shortcut;

use std::path::{Path, PathBuf};
use std::sync::Mutex;
use std::time::{Instant, UNIX_EPOCH};

use peering_core::ports::taskbar::{PinnedShortcut, TaskbarPins};

/// How long a read of the folder is reused. The catalogue is rebuilt every second, and the taskbar changes by hand.
const REUSE: std::time::Duration = std::time::Duration::from_secs(10);
/// A shortcut is a few hundred bytes; a larger file in the folder is not one worth reading.
const LARGEST_SHORTCUT_BYTES: u64 = 256 * 1024;

/// Where Explorer keeps the taskbar's pinned shortcuts, under the roaming application data folder.
pub fn pinned_directory(application_data: &Path) -> PathBuf {
    application_data.join(r"Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar")
}

/// The taskbar of the signed-in user. Without a profile folder it reads nothing.
pub struct WindowsTaskbarPins {
    directory: Option<PathBuf>,
    last: Mutex<Option<(Instant, Vec<PinnedShortcut>)>>,
}

impl WindowsTaskbarPins {
    pub fn from_environment() -> Self {
        Self::reading(std::env::var_os("APPDATA").map(|folder| pinned_directory(Path::new(&folder))))
    }

    fn reading(directory: Option<PathBuf>) -> Self {
        Self { directory, last: Mutex::new(None) }
    }
}

impl TaskbarPins for WindowsTaskbarPins {
    fn shortcuts(&self) -> Vec<PinnedShortcut> {
        let Some(directory) = &self.directory else {
            return Vec::new();
        };
        let mut last = self.last.lock().unwrap_or_else(std::sync::PoisonError::into_inner);
        if let Some((read_at, shortcuts)) = last.as_ref() {
            if read_at.elapsed() < REUSE {
                return shortcuts.clone();
            }
        }
        let shortcuts = read_shortcuts(directory);
        *last = Some((Instant::now(), shortcuts.clone()));
        shortcuts
    }
}

/// Every readable `.lnk` in the folder. A folder that is missing, or a file that cannot be read, is skipped: a taskbar with no
/// pins and one that cannot be read look the same to the phone, and neither is worth failing a catalogue for.
fn read_shortcuts(directory: &Path) -> Vec<PinnedShortcut> {
    let Ok(entries) = std::fs::read_dir(directory) else {
        return Vec::new();
    };
    entries.filter_map(Result::ok).filter_map(|entry| read_shortcut(&entry.path())).collect()
}

fn read_shortcut(path: &Path) -> Option<PinnedShortcut> {
    let file_name = path.file_name()?.to_string_lossy().into_owned();
    if !file_name.to_lowercase().ends_with(".lnk") {
        return None;
    }
    let metadata = std::fs::metadata(path).ok().filter(|metadata| metadata.is_file() && metadata.len() <= LARGEST_SHORTCUT_BYTES)?;
    let pinned_at = metadata.modified().ok().and_then(|time| time.duration_since(UNIX_EPOCH).ok()).map_or(0, |elapsed| elapsed.as_secs());
    let target = std::fs::read(path).ok().and_then(|bytes| shortcut::target_of(&bytes));
    Some(PinnedShortcut { file_name, pinned_at, target })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn scratch(name: &str) -> PathBuf {
        let directory = std::env::temp_dir().join(format!("peering-taskbar-{name}-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&directory);
        std::fs::create_dir_all(&directory).expect("a scratch folder");
        directory
    }

    /// A shortcut with only a relative path, the smallest file `target_of` reads.
    fn shortcut_to(target: &str) -> Vec<u8> {
        let mut bytes = vec![0u8; 0x4C];
        bytes[..4].copy_from_slice(&0x4Cu32.to_le_bytes());
        bytes[0x14..0x18].copy_from_slice(&(1u32 << 3).to_le_bytes());
        bytes.extend((target.len() as u16).to_le_bytes());
        bytes.extend(target.bytes());
        bytes
    }

    #[test]
    fn the_pin_folder_is_under_the_roaming_data_folder() {
        let folder = pinned_directory(Path::new("base"));
        assert!(folder.ends_with(r"Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar"));
    }

    #[test]
    fn only_shortcut_files_are_read_and_each_names_its_target() {
        let directory = scratch("read");
        std::fs::write(directory.join("Tool.lnk"), shortcut_to(r"C:\Tools\Tool.exe")).expect("write");
        std::fs::write(directory.join("Upper.LNK"), shortcut_to("up.exe")).expect("write");
        std::fs::write(directory.join("notes.txt"), "not a shortcut").expect("write");
        std::fs::write(directory.join("broken.lnk"), "garbage").expect("write");
        let mut found = read_shortcuts(&directory);
        found.sort_by(|left, right| left.file_name.cmp(&right.file_name));
        let seen: Vec<(&str, Option<&str>)> = found.iter().map(|pin| (pin.file_name.as_str(), pin.target.as_deref())).collect();
        assert_eq!(seen, [("Tool.lnk", Some(r"C:\Tools\Tool.exe")), ("Upper.LNK", Some("up.exe")), ("broken.lnk", None)]);
        let _ = std::fs::remove_dir_all(&directory);
    }

    #[test]
    fn a_missing_folder_or_profile_reads_as_no_pins() {
        assert!(read_shortcuts(Path::new("no-such-folder-for-peering")).is_empty());
        assert!(WindowsTaskbarPins::reading(None).shortcuts().is_empty());
    }

    #[test]
    fn a_read_is_reused_until_it_ages_out() {
        let directory = scratch("reuse");
        std::fs::write(directory.join("a.lnk"), shortcut_to("a.exe")).expect("write");
        let pins = WindowsTaskbarPins::reading(Some(directory.clone()));
        assert_eq!(pins.shortcuts().len(), 1);
        std::fs::write(directory.join("b.lnk"), shortcut_to("b.exe")).expect("write");
        assert_eq!(pins.shortcuts().len(), 1);
        let _ = std::fs::remove_dir_all(&directory);
    }
}
