//! A clipboard held in memory.

use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Mutex, PoisonError};

use crate::ports::clipboard::{Clipboard, ClipboardContent, ClipboardCopy, ClipboardError};

#[derive(Default)]
pub struct MemoryClipboard {
    content: Mutex<Option<ClipboardContent>>,
    failure: Mutex<Option<ClipboardError>>,
    concealed: AtomicBool,
}

impl MemoryClipboard {
    pub fn holding(content: ClipboardContent) -> Self {
        Self { content: Mutex::new(Some(content)), ..Self::default() }
    }

    /// Marks what is held as a secret, as a password manager does.
    pub fn conceal(&self) {
        self.concealed.store(true, Ordering::SeqCst);
    }

    /// Makes every later read and write fail with `error`.
    pub fn fail_with(&self, error: ClipboardError) {
        *self.failure.lock().unwrap_or_else(PoisonError::into_inner) = Some(error);
    }

    pub fn current(&self) -> Option<ClipboardContent> {
        self.content.lock().unwrap_or_else(PoisonError::into_inner).clone()
    }

    fn failed(&self) -> Option<ClipboardError> {
        self.failure.lock().unwrap_or_else(PoisonError::into_inner).clone()
    }
}

impl Clipboard for MemoryClipboard {
    fn read(&self) -> Result<ClipboardCopy, ClipboardError> {
        if let Some(error) = self.failed() {
            return Err(error);
        }
        Ok(ClipboardCopy { content: self.current().unwrap_or(ClipboardContent::Empty), concealed: self.concealed.load(Ordering::SeqCst) })
    }

    fn write(&self, content: &ClipboardContent) -> Result<(), ClipboardError> {
        if let Some(error) = self.failed() {
            return Err(error);
        }
        if *content != ClipboardContent::Empty {
            *self.content.lock().unwrap_or_else(PoisonError::into_inner) = Some(content.clone());
        }
        Ok(())
    }
}
