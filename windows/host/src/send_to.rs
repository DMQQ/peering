//! Explorer's Send to entry: `peering-host.exe --send <path>...` is a second launch that hands what was chosen to the host that
//! is already running. The paths travel through a spool folder, because the first host is another process and a path list is
//! too long for an event; the launch signals the host and exits, and the host reads the folder.

use std::fs;
use std::io::{self, Write};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU64, Ordering};

/// The argument the Send to shortcut passes before the paths Explorer appends.
pub const SEND_ARGUMENT: &str = "--send";
/// The folder under the host's data folder that requests wait in until the running host reads them.
pub const SPOOL_FOLDER: &str = "send-requests";
/// More than this in one request is not something a person chose by hand; the rest is dropped.
const MAXIMUM_PATHS: usize = 500;
/// A request file larger than this is not one this host wrote.
const MAXIMUM_REQUEST_BYTES: u64 = 512 * 1024;
const REQUEST_EXTENSION: &str = "txt";

/// The paths of a Send to launch, or `None` when the command line is anything else. Empty arguments are skipped, a path that
/// is not absolute is refused (it would be read against whatever folder the host runs in), and a repeat is sent once.
pub fn send_request(arguments: &[String]) -> Option<Vec<PathBuf>> {
    let (first, rest) = arguments.split_first()?;
    if first != SEND_ARGUMENT {
        return None;
    }
    let mut paths: Vec<PathBuf> = Vec::new();
    for argument in rest.iter().map(|argument| argument.trim()).filter(|argument| !argument.is_empty()) {
        let path = PathBuf::from(argument);
        if path.is_absolute() && !paths.contains(&path) {
            paths.push(path);
        }
        if paths.len() == MAXIMUM_PATHS {
            break;
        }
    }
    Some(paths)
}

/// Leaves `paths` in `spool` for the running host. Written under a temporary name and renamed, so the host never reads half.
pub fn write_request(spool: &Path, paths: &[PathBuf]) -> io::Result<()> {
    static SEQUENCE: AtomicU64 = AtomicU64::new(0);
    fs::create_dir_all(spool)?;
    let name = format!("{}-{}", std::process::id(), SEQUENCE.fetch_add(1, Ordering::Relaxed));
    let partial = spool.join(format!("{name}.part"));
    let mut file = fs::File::create(&partial)?;
    for path in paths {
        writeln!(file, "{}", path.display())?;
    }
    file.sync_all()?;
    fs::rename(&partial, spool.join(format!("{name}.{REQUEST_EXTENSION}")))
}

/// Every request waiting in `spool`, in the order of their names, each deleted as it is read. A file that cannot be read, or is too large,
/// is deleted and skipped.
pub fn take_requests(spool: &Path) -> Vec<Vec<PathBuf>> {
    let Ok(entries) = fs::read_dir(spool) else {
        return Vec::new();
    };
    let mut files: Vec<PathBuf> =
        entries.filter_map(Result::ok).map(|entry| entry.path()).filter(|path| path.extension().is_some_and(|extension| extension == REQUEST_EXTENSION)).collect();
    files.sort();
    let mut requests = Vec::new();
    for file in files {
        let small = fs::metadata(&file).is_ok_and(|metadata| metadata.len() <= MAXIMUM_REQUEST_BYTES);
        let text = if small { fs::read_to_string(&file).ok() } else { None };
        // A file that cannot be deleted is sent again at the next request, and there is nothing better to do with it.
        let _removed = fs::remove_file(&file);
        let paths: Vec<PathBuf> = text.iter().flat_map(|text| text.lines()).filter(|line| !line.is_empty()).map(PathBuf::from).filter(|path| path.is_absolute()).take(MAXIMUM_PATHS).collect();
        if !paths.is_empty() {
            requests.push(paths);
        }
    }
    requests
}

#[cfg(test)]
mod tests {
    use super::*;

    fn arguments(items: &[&str]) -> Vec<String> {
        items.iter().map(|item| (*item).to_owned()).collect()
    }

    fn scratch(name: &str) -> PathBuf {
        let directory = std::env::temp_dir().join(format!("peering-send-to-{}-{name}", std::process::id()));
        let _cleared = fs::remove_dir_all(&directory);
        directory
    }

    #[cfg(windows)]
    const ONE: &str = "C:\\Users\\me\\a.txt";
    #[cfg(windows)]
    const TWO: &str = "C:\\Users\\me\\My Folder";
    #[cfg(not(windows))]
    const ONE: &str = "/home/me/a.txt";
    #[cfg(not(windows))]
    const TWO: &str = "/home/me/My Folder";

    #[test]
    fn a_send_launch_carries_the_paths_after_the_flag() {
        assert_eq!(send_request(&arguments(&["--send", ONE, TWO])), Some(vec![PathBuf::from(ONE), PathBuf::from(TWO)]));
    }

    #[test]
    fn any_other_command_line_is_not_a_send() {
        assert_eq!(send_request(&[]), None);
        assert_eq!(send_request(&arguments(&[ONE])), None);
        assert_eq!(send_request(&arguments(&["--firewall-helper", "51515"])), None);
        assert_eq!(send_request(&arguments(&[ONE, "--send"])), None);
    }

    #[test]
    fn empty_relative_and_repeated_paths_are_dropped() {
        let sent = send_request(&arguments(&["--send", "", "  ", "relative.txt", "..", ONE, ONE])).expect("a send");
        assert_eq!(sent, vec![PathBuf::from(ONE)]);
    }

    #[test]
    fn a_send_with_nothing_usable_is_still_a_send_with_no_paths() {
        assert_eq!(send_request(&arguments(&["--send"])), Some(Vec::new()));
    }

    #[test]
    fn a_request_is_capped_at_the_most_a_person_could_choose() {
        let many: Vec<String> = std::iter::once(SEND_ARGUMENT.to_owned()).chain((0..MAXIMUM_PATHS + 50).map(|number| format!("{ONE}{number}"))).collect();
        assert_eq!(send_request(&many).map(|paths| paths.len()), Some(MAXIMUM_PATHS));
    }

    #[test]
    fn a_written_request_is_read_once_and_removed() {
        let spool = scratch("round-trip");
        write_request(&spool, &[PathBuf::from(ONE), PathBuf::from(TWO)]).expect("written");
        assert_eq!(take_requests(&spool), vec![vec![PathBuf::from(ONE), PathBuf::from(TWO)]]);
        assert!(take_requests(&spool).is_empty());
        let _cleared = fs::remove_dir_all(&spool);
    }

    #[test]
    fn requests_are_kept_apart_and_read_in_name_order() {
        let spool = scratch("order");
        write_request(&spool, &[PathBuf::from(ONE)]).expect("written");
        write_request(&spool, &[PathBuf::from(TWO)]).expect("written");
        assert_eq!(take_requests(&spool), vec![vec![PathBuf::from(ONE)], vec![PathBuf::from(TWO)]]);
        let _cleared = fs::remove_dir_all(&spool);
    }

    #[test]
    fn a_half_written_file_is_not_a_request() {
        let spool = scratch("partial");
        fs::create_dir_all(&spool).expect("made");
        fs::write(spool.join("9-9.part"), ONE).expect("written");
        assert!(take_requests(&spool).is_empty());
        let _cleared = fs::remove_dir_all(&spool);
    }

    #[test]
    fn a_relative_line_and_an_oversized_file_are_not_sent() {
        let spool = scratch("hostile");
        fs::create_dir_all(&spool).expect("made");
        fs::write(spool.join("1-1.txt"), format!("relative.txt\n{ONE}\n")).expect("written");
        fs::write(spool.join("1-2.txt"), vec![b'x'; MAXIMUM_REQUEST_BYTES as usize + 1]).expect("written");
        assert_eq!(take_requests(&spool), vec![vec![PathBuf::from(ONE)]]);
        assert!(fs::read_dir(&spool).expect("listed").next().is_none(), "both files were removed");
        let _cleared = fs::remove_dir_all(&spool);
    }

    #[test]
    fn a_missing_spool_folder_has_no_requests() {
        assert!(take_requests(&scratch("missing")).is_empty());
    }
}
