//! The shortcuts pinned to the taskbar. The Windows adapter reads the folder Explorer keeps them in; tests use a fixed list.

/// One pinned shortcut as the adapter found it, before the rules in `crate::taskbar_pins` choose and order.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PinnedShortcut {
    /// The shortcut's own file name, which breaks a tie between two pinned at the same moment.
    pub file_name: String,
    /// When the shortcut was last written, in seconds. The only order the shortcut files carry.
    pub pinned_at: u64,
    /// What the shortcut starts: a path or just a file name. `None` when the shortcut names no program the adapter could read.
    pub target: Option<String>,
}

pub trait TaskbarPins: Send + Sync {
    /// Every shortcut pinned to the taskbar, in no particular order.
    fn shortcuts(&self) -> Vec<PinnedShortcut>;
}

/// A host that cannot read its taskbar. The catalogue then leaves `dockBundleIdentifiers` out.
#[derive(Debug, Default)]
pub struct NoTaskbarPins;

impl TaskbarPins for NoTaskbarPins {
    fn shortcuts(&self) -> Vec<PinnedShortcut> {
        Vec::new()
    }
}
