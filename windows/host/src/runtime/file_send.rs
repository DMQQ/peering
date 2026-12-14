//! Sending a file or folder to the phone using this PC: what the disk says about each item, the offer frames, and the line
//! for the log. The rules are in `peering_core::file_send`.

use std::path::{Path, PathBuf};

use peering_core::file_send::{FileSendAvailability, FileSendOutcome, FileSendPlan, Phone, SendItem};

use super::control::RuntimeCommand;
use super::shared::HostState;
use super::terminal::session_id_source;

/// What the disk says about each path. A size that cannot be read is left out, and the phone's fetch refuses it if it must.
pub(super) fn read_items(paths: &[PathBuf]) -> Vec<SendItem> {
    paths.iter().map(|path| read_item(path)).collect()
}

/// What the disk says about the paths of each `SendFiles`, read before the shared lock is taken since a dead network share can
/// stall a read for a long time.
pub(super) fn read_requested(commands: &[RuntimeCommand]) -> Vec<Vec<SendItem>> {
    commands
        .iter()
        .filter_map(|command| match command {
            RuntimeCommand::SendFiles(paths) => Some(read_items(paths)),
            _ => None,
        })
        .collect()
}

fn read_item(path: &Path) -> SendItem {
    let metadata = std::fs::metadata(path).ok();
    let is_folder = metadata.as_ref().is_some_and(|metadata| metadata.is_dir());
    let readable = if is_folder { std::fs::read_dir(path).is_ok() } else { std::fs::File::open(path).is_ok() };
    SendItem {
        path: path.to_string_lossy().into_owned(),
        is_folder,
        byte_count: metadata.filter(|metadata| metadata.is_file()).map(|metadata| metadata.len()),
        is_readable: readable,
    }
}

impl HostState {
    /// One phone uses the PC at a time, so the newest session is the one sent to.
    /// The outcome, and how many offers could not be queued because the phone's session was already ending.
    pub(super) fn send_files(&mut self, items: &[SendItem]) -> (FileSendOutcome, usize) {
        let newest = self.sessions.iter().max_by_key(|(id, _)| **id).map(|(_, slot)| slot);
        let phone = newest.map(|slot| Phone { name: slot.client_name.clone(), accepts_file_offers: slot.accepts_file_offers });
        let plan = FileSendPlan::new(items, session_id_source());
        let outcome = FileSendOutcome::decide(&FileSendAvailability::of(phone.as_ref()), &plan);
        let mut unqueued = 0;
        if let (true, Some(slot)) = (outcome.sends_offers(), newest) {
            for offer in &plan.offers {
                // A queue that is full or gone means the phone is leaving; the offers are not kept for a later one.
                if offer.frame().is_none_or(|frame| slot.outbound.send(frame).is_err()) {
                    unqueued += 1;
                }
            }
        }
        (outcome, unqueued)
    }
}

/// The log line for what happened to one send.
pub(super) fn describe(outcome: &FileSendOutcome, unqueued: usize) -> String {
    match outcome {
        FileSendOutcome::Sent { names, phone_name, .. } if unqueued > 0 => {
            format!("{unqueued} of {} item(s) could not be queued for {phone_name}, which is disconnecting", names.len())
        }
        FileSendOutcome::Sent { names, phone_name, refusals } if refusals.is_empty() => format!("offered {} item(s) to {phone_name}", names.len()),
        FileSendOutcome::Sent { names, phone_name, refusals } => {
            format!("offered {} item(s) to {phone_name}; {} could not be sent", names.len(), refusals.len())
        }
        FileSendOutcome::NoPhone => "nothing was sent: no phone is connected".to_owned(),
        FileSendOutcome::PhoneNeedsUpdate { phone_name } => format!("nothing was sent: {phone_name} needs a newer Peering to receive files"),
        FileSendOutcome::Refused(refusals) => format!("nothing was sent: {} item(s) could not be sent", refusals.len()),
    }
}

#[cfg(test)]
mod tests {
    use peering_wire::file_offer::FileOffer;
    use peering_wire::framing::{Frame, MessageKind};

    use super::super::outbound::{outbound, OutboundReceiver};
    use super::super::shared::SessionSlot;
    use super::super::test_support::{runtime, slot};
    use peering_core::file_send::Refusal;

    use super::*;

    fn phone(name: &str, accepts: bool) -> (SessionSlot, OutboundReceiver<Frame>) {
        let (sender, receiver) = outbound();
        (SessionSlot { client_name: name.to_owned(), accepts_file_offers: accepts, outbound: sender, ..slot(name) }, receiver)
    }

    fn item(path: &str) -> SendItem {
        SendItem { path: path.to_owned(), is_folder: false, byte_count: Some(10), is_readable: true }
    }

    async fn next_offer(receiver: &mut OutboundReceiver<Frame>) -> FileOffer {
        let frame = receiver.recv().await.expect("an offer arrived");
        assert_eq!(frame.kind, MessageKind::FileOffer);
        serde_json::from_slice(&frame.payload).expect("the offer decodes")
    }

    #[test]
    fn a_phone_that_reads_offers_is_offered_each_item() {
        tokio::runtime::Builder::new_current_thread().build().unwrap().block_on(async {
            let runtime = runtime();
            let (slot, mut receiver) = phone("Pixel 9", true);
            runtime.shared.lock().sessions.insert(1, slot);
            let (outcome, _) = runtime.shared.lock().send_files(&[item(r"C:\a\one.txt"), item(r"C:\a\two.txt")]);
            assert!(outcome.sends_offers());
            assert_eq!(next_offer(&mut receiver).await.name, "one.txt");
            assert_eq!(next_offer(&mut receiver).await.name, "two.txt");
        });
    }

    #[test]
    fn a_phone_that_does_not_read_offers_is_sent_nothing() {
        tokio::runtime::Builder::new_current_thread().build().unwrap().block_on(async {
            let runtime = runtime();
            let (slot, mut receiver) = phone("Old phone", false);
            runtime.shared.lock().sessions.insert(1, slot);
            let (outcome, _) = runtime.shared.lock().send_files(&[item(r"C:\a\one.txt")]);
            assert_eq!(outcome, FileSendOutcome::PhoneNeedsUpdate { phone_name: "Old phone".into() });
            drop(runtime);
            assert!(receiver.recv().await.is_none(), "no frame was queued for it");
        });
    }

    #[test]
    fn with_no_phone_connected_nothing_is_sent() {
        let runtime = runtime();
        assert_eq!(runtime.shared.lock().send_files(&[item("C:/a/b")]).0, FileSendOutcome::NoPhone);
    }

    #[test]
    fn an_offer_that_cannot_be_queued_is_counted_and_not_reported_as_offered() {
        let runtime = runtime();
        let (slot, receiver) = phone("Pixel 9", true);
        drop(receiver);
        runtime.shared.lock().sessions.insert(1, slot);
        let (_, unqueued) = runtime.shared.lock().send_files(&[item("C:/a/x.txt"), item("C:/a/y.txt")]);
        assert_eq!(unqueued, 2);
    }

    #[test]
    fn the_newest_session_is_the_one_offered_to() {
        tokio::runtime::Builder::new_current_thread().build().unwrap().block_on(async {
            let runtime = runtime();
            let (first, mut first_receiver) = phone("First", true);
            let (second, mut second_receiver) = phone("Second", true);
            {
                let mut state = runtime.shared.lock();
                state.sessions.insert(1, first);
                state.sessions.insert(2, second);
                let (outcome, _) = state.send_files(&[item("C:/a/x.txt")]);
                assert!(matches!(outcome, FileSendOutcome::Sent { ref phone_name, .. } if phone_name == "Second"));
            }
            assert_eq!(next_offer(&mut second_receiver).await.name, "x.txt");
            drop(runtime);
            assert!(first_receiver.recv().await.is_none());
        });
    }

    #[test]
    fn what_the_disk_says_is_read_for_a_file_a_folder_and_a_missing_path() {
        let directory = std::env::temp_dir().join(format!("peering-file-send-{}", std::process::id()));
        std::fs::create_dir_all(&directory).unwrap();
        let file = directory.join("note.txt");
        std::fs::write(&file, b"12345").unwrap();
        let items = read_items(&[file.clone(), directory.clone(), directory.join("missing")]);
        assert_eq!((items[0].is_folder, items[0].byte_count, items[0].is_readable), (false, Some(5), true));
        assert_eq!((items[1].is_folder, items[1].byte_count, items[1].is_readable), (true, None, true));
        assert!(!items[2].is_readable);
        std::fs::remove_dir_all(&directory).unwrap();
    }

    #[test]
    fn the_command_sends_what_was_read_before_the_lock_and_does_not_read_the_disk_itself() {
        tokio::runtime::Builder::new_current_thread().build().unwrap().block_on(async {
            let runtime = runtime();
            let (slot, mut receiver) = phone("Pixel 9", true);
            {
                let mut state = runtime.shared.lock();
                state.sessions.insert(1, slot);
                let never_read = PathBuf::from(r"Z:\nowhere\unreachable.txt");
                let commands = vec![RuntimeCommand::SendFiles(vec![never_read])];
                state.apply_commands(commands, vec![vec![item(r"C:\a\prepared.txt")]]);
            }
            assert_eq!(next_offer(&mut receiver).await.name, "prepared.txt");
        });
    }

    #[test]
    fn each_send_command_is_read_in_order_and_other_commands_are_skipped() {
        let first = PathBuf::from("a-missing-first");
        let second = PathBuf::from("a-missing-second");
        let read = read_requested(&[RuntimeCommand::SendFiles(vec![first]), RuntimeCommand::SetHosting(true), RuntimeCommand::SendFiles(vec![second])]);
        assert_eq!(read.len(), 2);
        assert_eq!(read[0][0].name(), "a-missing-first");
        assert_eq!(read[1][0].name(), "a-missing-second");
    }

    #[test]
    fn the_log_line_says_what_happened() {
        assert_eq!(describe(&FileSendOutcome::NoPhone, 0), "nothing was sent: no phone is connected");
        let sent = FileSendOutcome::Sent { names: vec!["a".into()], phone_name: "Pixel".into(), refusals: vec![Refusal::Unreadable { name: "b".into() }] };
        assert_eq!(describe(&sent, 0), "offered 1 item(s) to Pixel; 1 could not be sent");
        assert_eq!(describe(&sent, 1), "1 of 1 item(s) could not be queued for Pixel, which is disconnecting");
    }
}
