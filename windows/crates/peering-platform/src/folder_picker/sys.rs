//! Unverified: written against the `windows` 0.58 API and not run on Windows.

use std::path::PathBuf;

use windows::Win32::System::Com::{CoCreateInstance, CoInitializeEx, CoTaskMemFree, CoUninitialize, CLSCTX_INPROC_SERVER, COINIT_APARTMENTTHREADED};
use windows::Win32::UI::Shell::{FileOpenDialog, IFileOpenDialog, FOS_FORCEFILESYSTEM, FOS_PICKFOLDERS, SIGDN_FILESYSPATH};

/// Blocks until the person chooses a folder or cancels. Must be called on a thread of its own, since it initialises COM for it.
pub fn choose_folder() -> Option<PathBuf> {
    // SAFETY: COM is initialised for this thread before any call and released after the last, and the dialog and its result are
    // used only here. The path the shell hands back is copied and freed.
    unsafe {
        let initialised = CoInitializeEx(None, COINIT_APARTMENTTHREADED).is_ok();
        let chosen = ask();
        if initialised {
            CoUninitialize();
        }
        chosen
    }
}

unsafe fn ask() -> Option<PathBuf> {
    let dialog: IFileOpenDialog = CoCreateInstance(&FileOpenDialog, None, CLSCTX_INPROC_SERVER).ok()?;
    let options = dialog.GetOptions().ok()?;
    dialog.SetOptions(options | FOS_PICKFOLDERS | FOS_FORCEFILESYSTEM).ok()?;
    dialog.Show(None).ok()?;
    let item = dialog.GetResult().ok()?;
    let name = item.GetDisplayName(SIGDN_FILESYSPATH).ok()?;
    let path = name.to_string().ok().map(PathBuf::from);
    CoTaskMemFree(Some(name.0.cast_const().cast()));
    path
}
