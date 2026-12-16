//! Force-quitting a program from the phone: which names may be asked for, and what is ended. Mirrors
//! `apple/PeeringHost/Applications/HostModel+ForceQuit.swift`, which ends every regular copy of an app and never the host.
//! A program here is named by its executable's file name, such as `notepad.exe`.

use crate::ports::applications::ApplicationControl;

/// Programs the system or the shell depends on. Ending one logs the user out, blanks the desktop or stops the PC, so a
/// phone may not ask for them, whatever it names.
const PROTECTED_PROGRAMS: &[&str] = &[
    "system", "registry", "smss.exe", "csrss.exe", "wininit.exe", "winlogon.exe", "services.exe", "lsass.exe", "lsaiso.exe",
    "svchost.exe", "dwm.exe", "explorer.exe", "fontdrvhost.exe", "sihost.exe", "taskhostw.exe", "ctfmon.exe",
    "runtimebroker.exe", "searchhost.exe", "searchindexer.exe", "startmenuexperiencehost.exe", "shellexperiencehost.exe",
    "textinputhost.exe", "applicationframehost.exe", "audiodg.exe", "spoolsv.exe", "wudfhost.exe", "dllhost.exe",
    "msmpeng.exe", "securityhealthservice.exe", "logonui.exe", "userinit.exe", "lockapp.exe", "consent.exe",
];

/// The executable name this host runs under, which a second copy of it shares.
const HOST_PROGRAM: &str = "peering-host.exe";

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum QuitRefusal {
    /// Not a bare executable file name: a path, a wildcard-like name or nothing.
    NotAProgram,
    /// The system, the shell or this host.
    Protected,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum QuitOutcome {
    Refused(QuitRefusal),
    NotRunning,
    Ended { ended: usize, failed: usize },
}

/// The program's name as the process table spells it: trimmed and lower case, or `None` for anything that is not one file name.
pub fn program_name(identifier: &str) -> Option<String> {
    let name = identifier.trim().to_lowercase();
    let stem = name.strip_suffix(".exe")?;
    let plain = !stem.is_empty() && name.len() <= 260 && !name.contains(['\\', '/', ':', '*', '?', '"', '<', '>', '|']);
    plain.then_some(name)
}

pub fn is_protected(program: &str) -> bool {
    program == HOST_PROGRAM || PROTECTED_PROGRAMS.contains(&program)
}

/// Ends every process of `identifier` in the user's session. A name that matches the host's own process id is refused
/// whole, so a renamed copy of the host cannot be used to cut a phone off either.
pub fn force_quit(control: &dyn ApplicationControl, identifier: &str) -> QuitOutcome {
    let Some(program) = program_name(identifier) else {
        return QuitOutcome::Refused(QuitRefusal::NotAProgram);
    };
    if is_protected(&program) {
        return QuitOutcome::Refused(QuitRefusal::Protected);
    }
    let own = control.own_process_id();
    let matching: Vec<u32> = control.processes().into_iter().filter(|process| process.program == program).map(|process| process.id).collect();
    if matching.contains(&own) {
        return QuitOutcome::Refused(QuitRefusal::Protected);
    }
    if matching.is_empty() {
        return QuitOutcome::NotRunning;
    }
    let failed = matching.iter().filter(|id| !control.terminate(**id)).count();
    QuitOutcome::Ended { ended: matching.len() - failed, failed }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::fakes::applications::FakeApplications;

    const HOST: u32 = 900;

    fn table() -> FakeApplications {
        FakeApplications::new(
            &[(10, "notepad.exe"), (11, "notepad.exe"), (12, "calc.exe"), (4, "explorer.exe"), (HOST, "peering-host.exe"), (77, "renamed.exe")],
            HOST,
        )
    }

    #[test]
    fn every_copy_of_the_program_is_ended_and_nothing_else() {
        let applications = table();
        assert_eq!(force_quit(&applications, "notepad.exe"), QuitOutcome::Ended { ended: 2, failed: 0 });
        assert_eq!(applications.ended(), vec![10, 11]);
    }

    #[test]
    fn the_name_is_matched_without_regard_to_case_or_padding() {
        let applications = table();
        assert_eq!(force_quit(&applications, "  Notepad.EXE "), QuitOutcome::Ended { ended: 2, failed: 0 });
    }

    #[test]
    fn the_shell_and_system_programs_are_refused_even_when_running() {
        let applications = table();
        for name in ["explorer.exe", "csrss.exe", "winlogon.exe", "services.exe", "lsass.exe", "svchost.exe", "dwm.exe", "EXPLORER.EXE"] {
            assert_eq!(force_quit(&applications, name), QuitOutcome::Refused(QuitRefusal::Protected), "{name}");
        }
        assert!(applications.ended().is_empty());
    }

    #[test]
    fn the_host_is_never_ended_by_name() {
        let applications = table();
        assert_eq!(force_quit(&applications, "peering-host.exe"), QuitOutcome::Refused(QuitRefusal::Protected));
        assert!(applications.ended().is_empty());
    }

    #[test]
    fn a_program_whose_name_matches_the_hosts_own_process_is_refused_whole() {
        let applications = FakeApplications::new(&[(HOST, "renamed.exe"), (77, "renamed.exe")], HOST);
        assert_eq!(force_quit(&applications, "renamed.exe"), QuitOutcome::Refused(QuitRefusal::Protected));
        assert!(applications.ended().is_empty());
    }

    #[test]
    fn what_is_not_one_executable_name_is_refused() {
        let applications = table();
        for name in ["", ".exe", "notepad", "C:\\Windows\\notepad.exe", "..\\notepad.exe", "dir/notepad.exe", "note*.exe"] {
            assert_eq!(force_quit(&applications, name), QuitOutcome::Refused(QuitRefusal::NotAProgram), "{name:?}");
        }
    }

    #[test]
    fn a_program_that_is_not_running_is_reported_as_such() {
        assert_eq!(force_quit(&table(), "winword.exe"), QuitOutcome::NotRunning);
    }

    #[test]
    fn a_process_that_will_not_end_is_counted_and_the_rest_still_end() {
        let applications = table().refusing(&[10]);
        assert_eq!(force_quit(&applications, "notepad.exe"), QuitOutcome::Ended { ended: 1, failed: 1 });
        assert_eq!(applications.ended(), vec![11]);
    }
}
