//! What the tray's entries do when chosen, run outside any frame because the window may be hidden. Windows only, like `app`.

use std::thread;
use std::time::Duration;

use super::model::{MenuAction, MenuModel};
use super::window_control::WindowControl;
use crate::runtime::{HostHandle, RuntimeCommand};

/// The longest Quit waits for the phones to be let go. The tray does not answer meanwhile.
const QUIT_LIMIT: Duration = Duration::from_secs(1);

/// What a tray choice does. It runs outside any frame, because the window may be hidden and then gets none.
pub(super) fn tray_choice(handle: HostHandle, window: WindowControl) -> impl Fn(MenuAction) + Send + Sync + 'static {
    move |action| match action {
        MenuAction::Quit => quit(&handle),
        MenuAction::ShowPairingCode | MenuAction::ShowDevices | MenuAction::OpenSettings => window.show(),
        MenuAction::SendFile => send_chosen_files(handle.clone()),
        MenuAction::SendFolder => send_chosen_folder(handle.clone()),
        MenuAction::ToggleHosting => {
            let command = MenuModel::new(handle.snapshot()).command_for(action);
            if command.is_some_and(|command| !handle.send(command)) {
                quit(&handle);
            }
        }
    }
}

/// No frame will run to close the window, and nothing is left to save: settings are written as they change.
fn quit(handle: &HostHandle) -> ! {
    handle.end_sessions_for_quit(QUIT_LIMIT);
    std::process::exit(0);
}

/// The file chooser blocks until it closes, so it runs on its own thread and the tray stays responsive.
fn send_chosen_files(handle: HostHandle) {
    let started = thread::Builder::new().name("send-file-picker".to_owned()).spawn(move || {
        let paths = super::file_picker::choose_files();
        if !paths.is_empty() {
            handle.send(RuntimeCommand::SendFiles(paths));
        }
    });
    if let Err(error) = started {
        crate::logfile::record(&format!("could not open the file chooser: {error}"));
    }
}

/// The folder chooser blocks like the file chooser, so it has its own thread too.
fn send_chosen_folder(handle: HostHandle) {
    let started = thread::Builder::new().name("send-folder-picker".to_owned()).spawn(move || {
        if let Some(folder) = peering_platform::folder_picker::choose_folder() {
            handle.send(RuntimeCommand::SendFiles(vec![folder]));
        }
    });
    if let Err(error) = started {
        crate::logfile::record(&format!("could not open the folder chooser: {error}"));
    }
}
