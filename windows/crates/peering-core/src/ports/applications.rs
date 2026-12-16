//! The programs running in the signed-in user's session, and the means to end one. The Windows adapter walks the process
//! table; tests use the recording fake.

/// One running process, named as the phone names a program: the executable's file name in lower case, `notepad.exe`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct RunningProcess {
    pub id: u32,
    pub program: String,
}

pub trait ApplicationControl: Send + Sync {
    /// Whether this host can end programs. The hello advertises `quitsApplications` only when this is true.
    fn can_end_programs(&self) -> bool {
        false
    }

    /// The processes in the user's own session, never those of another session or of the system.
    fn processes(&self) -> Vec<RunningProcess> {
        Vec::new()
    }

    /// Ends one process at once, asking it nothing. Returns whether it ended.
    fn terminate(&self, _process_id: u32) -> bool {
        false
    }

    /// The host's own process, which a phone must never be able to end: it would cut the phone off.
    fn own_process_id(&self) -> u32 {
        0
    }
}

/// A host that cannot end programs.
pub struct NoApplications;

impl ApplicationControl for NoApplications {}
