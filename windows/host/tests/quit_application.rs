//! A phone's force-quit of a program, against a host whose process table is a fake: what the hello says, what is ended and
//! what is never ended.

mod support;

use std::sync::Arc;

use peering_core::fakes::applications::FakeApplications;
use peering_host::runtime::HostExtras;
use peering_wire::command::RemoteCommand;
use support::*;

const HOST_PROCESS: u32 = 900;

fn table() -> Arc<FakeApplications> {
    Arc::new(FakeApplications::new(&[(10, "notepad.exe"), (11, "notepad.exe"), (4, "explorer.exe"), (HOST_PROCESS, "peering-host.exe")], HOST_PROCESS))
}

fn applications_in(applications: Arc<FakeApplications>) -> HostExtras {
    HostExtras { applications, ..Default::default() }
}

fn quit(program: &str) -> RemoteCommand {
    RemoteCommand::QuitApplication { bundle_identifier: program.to_owned() }
}

#[test]
fn the_hello_offers_quitting_only_when_the_host_can_end_programs() {
    run(async {
        let able = harness_with_extras(applications_in(table()));
        assert_eq!(paired_server_hello(&able.runtime).await.quits_applications, Some(true));
        let unable = harness();
        assert_eq!(paired_server_hello(&unable.runtime).await.quits_applications, None);
    });
}

#[test]
fn every_copy_of_the_named_program_is_ended_and_the_session_stays_open() {
    run(async {
        let applications = table();
        let harness = harness_with_extras(applications_in(applications.clone()));
        let mut phone = paired_phone(&harness.runtime).await;
        phone.send_command(&quit("notepad.exe")).await;
        until(|| (applications.ended().len() == 2).then_some(())).await;
        assert_eq!(applications.ended(), vec![10, 11]);
        phone.sync().await;
    });
}

#[test]
fn the_shell_and_the_host_itself_are_never_ended() {
    run(async {
        let applications = table();
        let harness = harness_with_extras(applications_in(applications.clone()));
        let mut phone = paired_phone(&harness.runtime).await;
        phone.send_command(&quit("explorer.exe")).await;
        phone.send_command(&quit("peering-host.exe")).await;
        phone.send_command(&quit("notepad.exe")).await;
        until(|| (applications.ended().len() == 2).then_some(())).await;
        assert_eq!(applications.ended(), vec![10, 11]);
        phone.sync().await;
    });
}
