//! Which taskbar pins the phone's dock shows, and in what order. The shortcuts are read by the platform adapter; the choice is
//! made here so it is tested on any OS.
//!
//! The taskbar's own order lives in the `Taskband` registry value `FavoritesResolve`, a shell item list that is not documented
//! and changes between Windows builds, so it is not parsed. The shortcut files carry no order, so the pins are ordered by when
//! each shortcut was written, oldest first. That is the order they were pinned in; a pin the user dragged to a new place on the
//! taskbar keeps its old place here.

use crate::ports::taskbar::PinnedShortcut;

/// The most pins named. A taskbar rarely holds more, and the list shares the catalogue's frame with the windows.
const MAXIMUM_PINNED_PROGRAMS: usize = 30;

/// The programs the taskbar has pinned, as the phone names a program: the executable's file name in lower case. A shortcut
/// that does not start an executable (a folder, a document, a script) or whose target could not be read is skipped, and a
/// program pinned twice appears once, at its first place.
pub fn pinned_programs(shortcuts: &[PinnedShortcut]) -> Vec<String> {
    let mut ordered: Vec<&PinnedShortcut> = shortcuts.iter().collect();
    ordered.sort_by_key(|shortcut| (shortcut.pinned_at, shortcut.file_name.to_lowercase()));
    let mut programs: Vec<String> = Vec::new();
    for program in ordered.into_iter().filter_map(|shortcut| executable_name(shortcut.target.as_deref()?)) {
        if !programs.contains(&program) {
            programs.push(program);
        }
    }
    programs.truncate(MAXIMUM_PINNED_PROGRAMS);
    programs
}

/// The last part of a path, lower case, when it ends in `.exe`.
fn executable_name(target: &str) -> Option<String> {
    let name = target.rsplit(['\\', '/']).next()?.trim().to_lowercase();
    (name.len() > ".exe".len() && name.ends_with(".exe")).then_some(name)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn shortcut(name: &str, pinned_at: u64, target: Option<&str>) -> PinnedShortcut {
        PinnedShortcut { file_name: name.to_owned(), pinned_at, target: target.map(str::to_owned) }
    }

    #[test]
    fn pins_are_listed_oldest_first_whatever_order_they_were_read_in() {
        let read = [
            shortcut("Code.lnk", 30, Some("C:\\Program Files\\Microsoft VS Code\\Code.exe")),
            shortcut("Chrome.lnk", 10, Some("C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe")),
            shortcut("Notepad.lnk", 20, Some("C:\\Windows\\System32\\notepad.exe")),
        ];
        assert_eq!(pinned_programs(&read), ["chrome.exe", "notepad.exe", "code.exe"]);
    }

    #[test]
    fn two_pins_written_at_the_same_moment_are_ordered_by_file_name() {
        let read = [shortcut("b.lnk", 5, Some("b.exe")), shortcut("A.lnk", 5, Some("a.exe"))];
        assert_eq!(pinned_programs(&read), ["a.exe", "b.exe"]);
    }

    #[test]
    fn a_program_pinned_twice_is_named_once_at_its_first_place() {
        let read = [
            shortcut("one.lnk", 1, Some("C:\\x\\app.exe")),
            shortcut("two.lnk", 2, Some("C:\\y\\other.exe")),
            shortcut("three.lnk", 3, Some("D:\\elsewhere\\APP.EXE")),
        ];
        assert_eq!(pinned_programs(&read), ["app.exe", "other.exe"]);
    }

    #[test]
    fn shortcuts_that_do_not_start_a_program_are_skipped() {
        let read = [
            shortcut("folder.lnk", 1, Some("C:\\Users\\me\\Documents")),
            shortcut("script.lnk", 2, Some("C:\\tools\\run.bat")),
            shortcut("unreadable.lnk", 3, None),
            shortcut("bare.lnk", 4, Some(".exe")),
            shortcut("real.lnk", 5, Some("C:\\tools\\Real.exe")),
        ];
        assert_eq!(pinned_programs(&read), ["real.exe"]);
    }

    #[test]
    fn a_bare_file_name_and_a_forward_slash_path_both_name_the_program() {
        let read = [shortcut("a.lnk", 1, Some("Slack.exe")), shortcut("b.lnk", 2, Some("C:/tools/Zoom.exe"))];
        assert_eq!(pinned_programs(&read), ["slack.exe", "zoom.exe"]);
    }

    #[test]
    fn an_empty_taskbar_names_nothing() {
        assert!(pinned_programs(&[]).is_empty());
    }

    #[test]
    fn a_crowded_taskbar_is_cut_to_the_limit() {
        let read: Vec<PinnedShortcut> = (0..100).map(|index| shortcut(&format!("{index}.lnk"), index, Some(&format!("p{index}.exe")))).collect();
        assert_eq!(pinned_programs(&read).len(), MAXIMUM_PINNED_PROGRAMS);
    }
}
