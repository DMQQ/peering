//! The Windows folder chooser for "Send a folder to the phone". The common file dialog cannot choose a folder, so this is the
//! item dialog in folder mode. `folder_picker/sys.rs` makes the calls.

#[cfg(windows)]
mod sys;

#[cfg(windows)]
pub use sys::choose_folder;
