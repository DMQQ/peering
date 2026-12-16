//! The window the person is working in. The Windows adapter asks for the foreground window and the program that owns it; tests
//! use a scripted one.

/// The foreground window as the adapter read it. A field is empty when the system would not say.
#[derive(Debug, Clone, PartialEq, Eq, Default)]
pub struct ForegroundWindow {
    /// The program's display name, as the phone shows it: `Notepad`.
    pub application: String,
    /// The program's executable file name in lower case, which is the phone's bundle identifier: `notepad.exe`.
    pub program: String,
    pub title: String,
    /// The window belongs to this host, so it is not what the person is working in.
    pub own_program: bool,
}

pub trait ForegroundSource: Send + Sync {
    /// The window in front now, or `None` when there is none to read (the secure desktop, a switch in progress). Never blocks
    /// for long, but it makes system calls, so it is called with no lock held.
    fn window(&self) -> Option<ForegroundWindow>;
}

/// A host that cannot read the foreground window. A phone is never sent a frontmost application.
#[derive(Debug, Default)]
pub struct NoForeground;

impl ForegroundSource for NoForeground {
    fn window(&self) -> Option<ForegroundWindow> {
        None
    }
}
