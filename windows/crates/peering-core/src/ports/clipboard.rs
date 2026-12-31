//! The PC's clipboard. Calls may wait on another program that holds it, so the host never calls this under its state lock.

use thiserror::Error;

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ClipboardContent {
    Empty,
    Text(String),
    /// A PNG.
    Image(Vec<u8>),
}

/// What was copied, and whether the program it came from marked it as a secret, as password managers do.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ClipboardCopy {
    pub content: ClipboardContent,
    pub concealed: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Error)]
pub enum ClipboardError {
    #[error("the clipboard is in use by another program")]
    Busy,
    #[error("the clipboard could not be read or written: {0}")]
    Failed(String),
}

pub trait Clipboard: Send + Sync {
    /// What the program that owns the clipboard offered first.
    fn read(&self) -> Result<ClipboardCopy, ClipboardError>;

    /// Replaces the clipboard. `Empty` leaves it as it is.
    fn write(&self, content: &ClipboardContent) -> Result<(), ClipboardError>;
}
