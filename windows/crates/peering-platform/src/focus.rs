//! The PC's keyboard focus through UI Automation, on a thread of its own because a program that has stopped answering holds a
//! UI Automation call for seconds. What counts as a text field, and where the caret is measured (`peering_core::focus::caret`), are pure and tested on any OS;
//! `focus/sys.rs` makes the calls.

#[cfg(windows)]
mod sys;

#[cfg(windows)]
pub use sys::UiaFocus;

/// `UIA_ControlTypeIds`.
const COMBO_BOX: i32 = 50003;
const EDIT: i32 = 50004;
const DOCUMENT: i32 = 50030;

/// What an element offers, as far as deciding whether it takes typing.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct ElementTraits {
    pub control_type: i32,
    /// `Some(false)` for a value that can be changed, `Some(true)` for one that cannot, `None` for an element with no value.
    pub value_read_only: Option<bool>,
}

/// Whether typing goes into the element. A plain edit takes it unless it says it is read only. A document (a web page, or a
/// rich text editor) and a combo box take it only when they report a value that can be changed, because a page as a whole
/// has the focus whenever no field does.
pub fn takes_typing(element: ElementTraits) -> bool {
    match element.control_type {
        EDIT => element.value_read_only != Some(true),
        DOCUMENT | COMBO_BOX => element.value_read_only == Some(false),
        _ => false,
    }
}

/// Programs whose text area is the whole screen of a shell, which is no use to mirror in a phone's text field.
const TERMINAL_PROGRAMS: [&str; 7] = ["windowsterminal.exe", "conhost.exe", "openconsole.exe", "cmd.exe", "powershell.exe", "pwsh.exe", "wezterm-gui.exe"];

/// `image` is a program's file name or full path.
pub fn is_terminal_program(image: &str) -> bool {
    let name = image.rsplit(['\\', '/']).next().unwrap_or(image).to_ascii_lowercase();
    TERMINAL_PROGRAMS.contains(&name.as_str())
}

/// UTF-16 length of text, or `None` when it is longer than `limit` and so was cut short.
pub fn utf16_length_within(text: &str, limit: usize) -> Option<u32> {
    let length = text.encode_utf16().count();
    (length <= limit).then_some(length as u32)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn traits(control_type: i32, value_read_only: Option<bool>) -> ElementTraits {
        ElementTraits { control_type, value_read_only }
    }

    #[test]
    fn an_edit_takes_typing_unless_it_is_read_only() {
        assert!(takes_typing(traits(EDIT, None)));
        assert!(takes_typing(traits(EDIT, Some(false))));
        assert!(!takes_typing(traits(EDIT, Some(true))));
    }

    #[test]
    fn a_page_takes_typing_only_when_it_reports_an_editable_value() {
        assert!(!takes_typing(traits(DOCUMENT, None)), "a web page as a whole");
        assert!(!takes_typing(traits(DOCUMENT, Some(true))));
        assert!(takes_typing(traits(DOCUMENT, Some(false))), "a rich text editor");
        assert!(takes_typing(traits(COMBO_BOX, Some(false))));
        assert!(!takes_typing(traits(COMBO_BOX, None)), "a drop down list");
    }

    #[test]
    fn buttons_and_labels_do_not_take_typing() {
        for control_type in [50000, 50020, 50025, 50033] {
            assert!(!takes_typing(traits(control_type, Some(false))), "{control_type}");
        }
    }

    #[test]
    fn terminals_are_known_by_file_name() {
        assert!(is_terminal_program("C:\\Program Files\\WindowsApps\\WindowsTerminal.exe"));
        assert!(is_terminal_program("pwsh.exe"));
        assert!(is_terminal_program("C:/Windows/System32/CMD.EXE"));
        assert!(!is_terminal_program("C:\\Windows\\notepad.exe"));
        assert!(!is_terminal_program("code.exe"));
    }

    #[test]
    fn text_longer_than_the_limit_has_no_known_length() {
        assert_eq!(utf16_length_within("abc", 3), Some(3));
        assert_eq!(utf16_length_within("abcd", 3), None);
        assert_eq!(utf16_length_within("\u{1F600}", 3), Some(2));
    }
}
