//! A foreground window the test chose and can change.

use std::sync::{Arc, Mutex};

use crate::ports::foreground::{ForegroundSource, ForegroundWindow};

/// Clones share one window, so a test keeps a handle after the source moves into the host.
#[derive(Clone, Default)]
pub struct ScriptedForeground(Arc<Mutex<Option<ForegroundWindow>>>);

impl ScriptedForeground {
    pub fn show(&self, window: Option<ForegroundWindow>) {
        *super::lock(&self.0) = window;
    }
}

impl ForegroundSource for ScriptedForeground {
    fn window(&self) -> Option<ForegroundWindow> {
        super::lock(&self.0).clone()
    }
}
