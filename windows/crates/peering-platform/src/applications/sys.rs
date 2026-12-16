//! Reads the process table and ends processes. Unverified: written against the `windows` 0.58 API and not run on Windows.

use peering_core::ports::applications::{ApplicationControl, RunningProcess};
use windows::Win32::Foundation::CloseHandle;
use windows::Win32::System::Diagnostics::ToolHelp::{
    CreateToolhelp32Snapshot, Process32FirstW, Process32NextW, PROCESSENTRY32W, TH32CS_SNAPPROCESS,
};
use windows::Win32::System::RemoteDesktop::ProcessIdToSessionId;
use windows::Win32::System::Threading::{GetCurrentProcessId, OpenProcess, TerminateProcess, PROCESS_TERMINATE};

use super::program_from_wide;

#[derive(Debug, Default)]
pub struct WindowsApplications;

impl ApplicationControl for WindowsApplications {
    fn can_end_programs(&self) -> bool {
        true
    }

    fn processes(&self) -> Vec<RunningProcess> {
        let own_session = session_of(self.own_process_id());
        let mut found = Vec::new();
        // SAFETY: a snapshot of the process table, closed below. The entry is initialised with its size as the API requires,
        // and each call only writes into it.
        unsafe {
            let Ok(snapshot) = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0) else {
                return found;
            };
            let mut entry = PROCESSENTRY32W { dwSize: std::mem::size_of::<PROCESSENTRY32W>() as u32, ..Default::default() };
            let mut more = Process32FirstW(snapshot, &mut entry).is_ok();
            while more {
                if own_session.is_some() && session_of(entry.th32ProcessID) == own_session {
                    found.push(RunningProcess { id: entry.th32ProcessID, program: program_from_wide(&entry.szExeFile) });
                }
                more = Process32NextW(snapshot, &mut entry).is_ok();
            }
            let _closed = CloseHandle(snapshot);
        }
        found
    }

    fn terminate(&self, process_id: u32) -> bool {
        // SAFETY: opens the process for termination only, ends it, and closes the handle. A process that is gone, or one this
        // user may not end, fails the open and is reported as not ended.
        unsafe {
            let Ok(process) = OpenProcess(PROCESS_TERMINATE, false, process_id) else {
                return false;
            };
            let ended = TerminateProcess(process, 1).is_ok();
            let _closed = CloseHandle(process);
            ended
        }
    }

    fn own_process_id(&self) -> u32 {
        // SAFETY: takes no arguments and cannot fail.
        unsafe { GetCurrentProcessId() }
    }
}

fn session_of(process_id: u32) -> Option<u32> {
    let mut session = 0u32;
    // SAFETY: writes one u32 through a valid pointer; a process that is gone fails the call.
    unsafe { ProcessIdToSessionId(process_id, &mut session) }.ok().map(|()| session)
}
