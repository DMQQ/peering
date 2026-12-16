//! One host per Windows session. A second launch asks the first to show its window, or to read the files Explorer's Send to
//! left for it, and exits, because two hosts share one port and two tray icons, and only one of them can be reached.

/// What a second launch asked the running host for.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Request {
    ShowWindow,
    SendFiles,
}

/// The request that the wait on the show event (index 0) and the send event (index 1) ended with, or `None` for a failed wait.
pub fn request_for_wait(result: u32) -> Option<Request> {
    match result {
        0 => Some(Request::ShowWindow),
        1 => Some(Request::SendFiles),
        _ => None,
    }
}

#[cfg(windows)]
mod sys {
    use windows::core::w;
    use windows::Win32::Foundation::{CloseHandle, GetLastError, ERROR_ALREADY_EXISTS, HANDLE};
    use windows::Win32::System::Threading::{
        CreateEventW, CreateMutexW, OpenEventW, SetEvent, WaitForMultipleObjects, EVENT_MODIFY_STATE, INFINITE,
    };

    /// The mutex and the event are `Local\`, so each signed-in user has their own host.
    pub struct Guard {
        mutex: HANDLE,
        show: HANDLE,
        send: HANDLE,
    }

    // SAFETY: both handles are kernel objects that are valid on any thread, and `Guard` only waits on and closes them.
    unsafe impl Send for Guard {}
    // SAFETY: waiting on an event from several threads at once is what kernel events are for; nothing else is shared.
    unsafe impl Sync for Guard {}

    pub enum Claim {
        First(Guard),
        /// Another host runs. It has not been asked anything yet.
        Taken(Running),
    }

    /// The host that is already running, to be asked for something before this launch exits.
    pub struct Running;

    impl Running {
        pub fn ask_to_show_window(&self) {
            signal(w!("Local\\PeeringHostShowWindow"));
        }

        /// The files must be in the spool folder before this is called, because the host reads them as soon as it wakes.
        pub fn ask_to_send_files(&self) {
            signal(w!("Local\\PeeringHostSendFiles"));
        }
    }

    fn signal(name: windows::core::PCWSTR) {
        // SAFETY: `name` is a static wide string, and the handle is closed after use.
        unsafe {
            if let Ok(event) = OpenEventW(EVENT_MODIFY_STATE, false, name) {
                let _signalled = SetEvent(event);
                let _closed = CloseHandle(event);
            }
        }
    }

    pub fn claim() -> Claim {
        // SAFETY: the names are static wide strings, and each handle is checked before use.
        unsafe {
            let Ok(mutex) = CreateMutexW(None, false, w!("Local\\PeeringHostSingleInstance")) else {
                // If the mutex cannot be made, running twice is better than not running.
                return Claim::First(Guard { mutex: HANDLE::default(), show: HANDLE::default(), send: HANDLE::default() });
            };
            if GetLastError() == ERROR_ALREADY_EXISTS {
                let _closed = CloseHandle(mutex);
                return Claim::Taken(Running);
            }
            let show = CreateEventW(None, false, false, w!("Local\\PeeringHostShowWindow")).unwrap_or_default();
            let send = CreateEventW(None, false, false, w!("Local\\PeeringHostSendFiles")).unwrap_or_default();
            Claim::First(Guard { mutex, show, send })
        }
    }

    impl Guard {
        /// Blocks until a launch is turned away, and says what it asked for. Returns `None` at once when there are no events to
        /// wait on, and when the wait fails.
        pub fn wait_for_request(&self) -> Option<super::Request> {
            if self.show.is_invalid() || self.send.is_invalid() {
                return None;
            }
            // SAFETY: both events are the ones this guard created and still owns.
            let result = unsafe { WaitForMultipleObjects(&[self.show, self.send], false, INFINITE) };
            super::request_for_wait(result.0)
        }
    }

    impl Drop for Guard {
        fn drop(&mut self) {
            // SAFETY: the handles are this guard's own and nothing uses them after it.
            unsafe {
                if !self.show.is_invalid() {
                    let _closed = CloseHandle(self.show);
                }
                if !self.send.is_invalid() {
                    let _closed = CloseHandle(self.send);
                }
                if !self.mutex.is_invalid() {
                    let _closed = CloseHandle(self.mutex);
                }
            }
        }
    }
}

#[cfg(windows)]
pub use sys::{claim, Claim, Guard, Running};

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_first_event_is_a_show_request_and_the_second_a_send() {
        assert_eq!(request_for_wait(0), Some(Request::ShowWindow));
        assert_eq!(request_for_wait(1), Some(Request::SendFiles));
    }

    #[test]
    fn a_timeout_or_a_failed_wait_asks_for_nothing() {
        assert_eq!(request_for_wait(0x102), None);
        assert_eq!(request_for_wait(u32::MAX), None);
    }
}
