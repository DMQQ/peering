//! The tray and the pairing window. `model` holds every decision and is tested on any OS; `tray` and `app` only draw
//! what the models say and are compiled for Windows only.

pub mod jobs;
pub mod model;
pub mod picked;
pub mod qr;
pub mod settings;

#[cfg(windows)]
mod app;
#[cfg(windows)]
mod file_picker;
#[cfg(windows)]
mod icon;
#[cfg(windows)]
mod launch_requests;
#[cfg(windows)]
mod pairing;
#[cfg(windows)]
mod settings_view;
#[cfg(windows)]
mod theme;
#[cfg(windows)]
mod tray;
#[cfg(windows)]
mod tray_actions;
#[cfg(windows)]
mod window_control;

#[cfg(windows)]
pub use app::run;
