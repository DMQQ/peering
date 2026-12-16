//! Which application is in front, and when the phone has to be told it changed. The host reads the foreground window; this
//! decides what is worth a frame, as the Mac's `FrontmostAppWatcher` does: only a change, never the host's own window.

use peering_wire::file_offer::FrontmostApp;

use crate::ports::foreground::ForegroundWindow;

/// A longer title is cut: the frame is read by a suggestion rule, not shown whole.
const MAXIMUM_TITLE_CHARACTERS: usize = 300;

#[derive(Debug, Default)]
pub struct FrontmostTracker {
    last: Option<FrontmostApp>,
}

impl FrontmostTracker {
    /// Takes one look at the foreground window. Returns the application to send when it differs from the last one sent.
    /// Nothing is sent for no window, for the host's own window (the settings the person opened, not their work) or for a
    /// window that names nothing, and the last application stands through them.
    pub fn look(&mut self, window: Option<ForegroundWindow>) -> Option<FrontmostApp> {
        let window = window.filter(|window| !window.own_program)?;
        let current = FrontmostApp {
            name: non_empty(&window.application),
            bundle_identifier: non_empty(&window.program),
            window_title: non_empty(&shortened(&window.title)),
        };
        if current == FrontmostApp::default() || self.last.as_ref() == Some(&current) {
            return None;
        }
        self.last = Some(current.clone());
        Some(current)
    }

    /// The application a phone that connects now has not yet been told.
    pub fn current(&self) -> Option<&FrontmostApp> {
        self.last.as_ref()
    }

    /// Forgets the last application, so the next look sends it again to whoever connects next.
    pub fn reset(&mut self) {
        self.last = None;
    }
}

fn non_empty(text: &str) -> Option<String> {
    let trimmed = text.trim();
    (!trimmed.is_empty()).then(|| trimmed.to_owned())
}

fn shortened(title: &str) -> String {
    title.chars().take(MAXIMUM_TITLE_CHARACTERS).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn window(application: &str, program: &str, title: &str) -> ForegroundWindow {
        ForegroundWindow { application: application.to_owned(), program: program.to_owned(), title: title.to_owned(), own_program: false }
    }

    fn notepad() -> ForegroundWindow {
        window("Notepad", "notepad.exe", "notes.txt - Notepad")
    }

    #[test]
    fn the_first_application_seen_is_sent_with_the_identifier_the_phone_uses() {
        let mut tracker = FrontmostTracker::default();
        let sent = tracker.look(Some(notepad())).expect("a first application is news");
        assert_eq!(sent.name.as_deref(), Some("Notepad"));
        assert_eq!(sent.bundle_identifier.as_deref(), Some("notepad.exe"));
        assert_eq!(sent.window_title.as_deref(), Some("notes.txt - Notepad"));
    }

    #[test]
    fn the_same_application_and_title_is_not_sent_twice() {
        let mut tracker = FrontmostTracker::default();
        tracker.look(Some(notepad()));
        assert_eq!(tracker.look(Some(notepad())), None);
    }

    #[test]
    fn a_new_title_in_the_same_application_is_sent() {
        let mut tracker = FrontmostTracker::default();
        tracker.look(Some(notepad()));
        let sent = tracker.look(Some(window("Notepad", "notepad.exe", "todo.txt - Notepad"))).expect("a changed title is news");
        assert_eq!(sent.window_title.as_deref(), Some("todo.txt - Notepad"));
    }

    #[test]
    fn another_application_is_sent() {
        let mut tracker = FrontmostTracker::default();
        tracker.look(Some(notepad()));
        let sent = tracker.look(Some(window("Chrome", "chrome.exe", ""))).expect("another application is news");
        assert_eq!(sent.bundle_identifier.as_deref(), Some("chrome.exe"));
        assert_eq!(sent.window_title, None);
    }

    #[test]
    fn the_hosts_own_window_in_front_changes_nothing() {
        let mut tracker = FrontmostTracker::default();
        tracker.look(Some(notepad()));
        let own = ForegroundWindow { own_program: true, ..window("Peering", "peering.exe", "Peering") };
        assert_eq!(tracker.look(Some(own)), None);
        assert_eq!(tracker.look(Some(notepad())), None, "the application before it still stands");
    }

    #[test]
    fn no_window_to_read_changes_nothing() {
        let mut tracker = FrontmostTracker::default();
        tracker.look(Some(notepad()));
        assert_eq!(tracker.look(None), None);
        assert_eq!(tracker.current().and_then(|app| app.name.as_deref()), Some("Notepad"));
    }

    #[test]
    fn a_window_that_names_nothing_is_not_sent() {
        let mut tracker = FrontmostTracker::default();
        assert_eq!(tracker.look(Some(window("", "", "  "))), None);
        assert_eq!(tracker.current(), None);
    }

    #[test]
    fn a_window_of_a_program_the_system_would_not_name_is_sent_by_its_title() {
        let mut tracker = FrontmostTracker::default();
        let sent = tracker.look(Some(window("", "", "Registry Editor"))).expect("a title is something");
        assert_eq!((sent.name, sent.bundle_identifier), (None, None));
        assert_eq!(sent.window_title.as_deref(), Some("Registry Editor"));
    }

    #[test]
    fn a_very_long_title_is_cut() {
        let mut tracker = FrontmostTracker::default();
        let sent = tracker.look(Some(window("Chrome", "chrome.exe", &"x".repeat(1000)))).expect("sent");
        assert_eq!(sent.window_title.map(|title| title.chars().count()), Some(MAXIMUM_TITLE_CHARACTERS));
    }

    #[test]
    fn after_a_reset_the_same_application_is_sent_again() {
        let mut tracker = FrontmostTracker::default();
        tracker.look(Some(notepad()));
        tracker.reset();
        assert_eq!(tracker.current(), None);
        assert!(tracker.look(Some(notepad())).is_some());
    }
}
