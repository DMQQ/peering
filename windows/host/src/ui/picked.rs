//! Reading what a Windows file chooser leaves in its buffer. Pure, so it is tested on any OS.

use std::path::PathBuf;

/// The chooser's multiple selection result is `folder\0name\0name\0\0`; a single choice is `full path\0\0`. An empty
/// buffer, or one that was never written, is no choice.
pub fn paths_from_buffer(buffer: &[u16]) -> Vec<PathBuf> {
    let mut parts = buffer.split(|unit| *unit == 0).take_while(|part| !part.is_empty()).map(String::from_utf16_lossy);
    let Some(first) = parts.next() else { return Vec::new() };
    let names: Vec<String> = parts.collect();
    if names.is_empty() {
        return vec![PathBuf::from(first)];
    }
    let folder = PathBuf::from(first);
    names.into_iter().map(|name| folder.join(name)).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn wide(text: &str) -> Vec<u16> {
        text.encode_utf16().collect()
    }

    #[test]
    fn a_single_choice_is_one_full_path() {
        assert_eq!(paths_from_buffer(&wide("C:\\Users\\me\\a.txt\0\0")), vec![PathBuf::from("C:\\Users\\me\\a.txt")]);
    }

    #[test]
    fn several_choices_are_the_folder_joined_to_each_name() {
        let paths = paths_from_buffer(&wide("C:\\Users\\me\0a.txt\0b c.txt\0\0"));
        assert_eq!(paths, vec![PathBuf::from("C:\\Users\\me").join("a.txt"), PathBuf::from("C:\\Users\\me").join("b c.txt")]);
    }

    #[test]
    fn nothing_chosen_is_no_paths() {
        assert!(paths_from_buffer(&[0, 0]).is_empty());
        assert!(paths_from_buffer(&[]).is_empty());
    }
}
