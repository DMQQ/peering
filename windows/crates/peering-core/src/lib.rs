//! Host session logic with no operating system dependency. Ports and fakes live in `ports`.

pub mod fakes;
pub mod ports;
pub mod settings;
pub mod admission;
pub mod audio;
pub mod calendar;
pub mod catalogue;
pub mod file_send;
pub mod files;
pub mod http;
pub mod focus;
pub mod install_entropy;
pub mod notice;
pub mod outbound;
pub mod paired_list;
pub mod pairing;
pub mod pointer;
pub mod preview;
pub mod push_tokens;
pub mod relay;
pub mod session;
pub mod supervision;
pub mod terminal;
pub mod update;
pub mod video;
