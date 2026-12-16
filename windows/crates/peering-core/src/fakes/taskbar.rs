//! A taskbar that holds the shortcuts a test chose.

use crate::ports::taskbar::{PinnedShortcut, TaskbarPins};

pub struct FixedTaskbarPins(pub Vec<PinnedShortcut>);

impl TaskbarPins for FixedTaskbarPins {
    fn shortcuts(&self) -> Vec<PinnedShortcut> {
        self.0.clone()
    }
}
