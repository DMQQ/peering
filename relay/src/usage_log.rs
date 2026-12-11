//! The relay-time counter's second home, on disk, written by a thread of its own.
//!
//! An append-only file with one JSON object per charge (`{"c":"<device id>","w":<window>,"s":<seconds>}`).
//! Serde rather than a hand-rolled format so a client id holding a pipe or a newline is stored and
//! read back unchanged, and one object per line so a machine that died mid-append costs one
//! charge rather than the file.
//!
//! **Nothing on the metering path waits for the disk.** A charge is queued to the writer thread,
//! which batches whatever has accumulated into one write and one `fsync`. The tracker's map is the
//! truth for the running process; the file bounds what a restart gives away. Anything the file
//! cannot take stays in the writer's own copy of the totals and is written out whole the next time
//! the file can be replaced, so a full disk loses nothing that a later rewrite can save.
//!
//! Compaction and reopening are retried with a growing delay, never on every charge: a rewrite
//! that fails once will usually fail again at once, and a relay that retried it per append would
//! spend its time on that.

use std::collections::HashMap;
use std::io;
use std::path::{Path, PathBuf};
use std::time::{Duration, Instant};

use serde::{Deserialize, Serialize};
use tracing::warn;

use crate::append_log::{self, LogFile, NotQueued, Schema, Writer, WriterHandle};

/// Seconds a client has used in one window.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub(crate) struct WindowUsage {
    pub window: u64,
    pub seconds: u64,
}

pub(crate) type Totals = HashMap<String, WindowUsage>;

#[derive(Serialize, Deserialize)]
struct UsageLine {
    /// The client's device id.
    c: String,
    /// The window the seconds belong to.
    w: u64,
    /// Seconds relayed in that window, for that one charge. What is read back is their sum.
    s: u64,
}

/// How large the log may grow before it is rewritten down to one line per client.
///
/// The test is "big *and* at most half of it would survive", not size alone: a file of distinct
/// clients has nothing to coalesce, and a rewrite that does not shrink it would happen again on
/// the next charge.
pub(crate) const COMPACT_BYTES: u64 = 4 * 1024 * 1024;

/// Charges queued for the writer before new ones wait in the overflow.
const QUEUE_DEPTH: usize = 8192;
const MAX_BATCH: usize = 512;
/// The writer's copy of the totals. Twice the tracker's own ceiling, because it is trimmed less often.
const MAX_MIRRORED_CLIENTS: usize = 40_000;
const BACKOFF_FIRST: Duration = Duration::from_secs(5);
const BACKOFF_LONGEST: Duration = Duration::from_secs(10 * 60);

/// Growing delay between attempts at something that failed.
#[derive(Default)]
struct Backoff {
    failures: u32,
    retry_at: Option<Instant>,
}

impl Backoff {
    fn ready(&self, now: Instant) -> bool {
        self.retry_at.is_none_or(|at| now >= at)
    }

    fn failed(&mut self, now: Instant) {
        let delay = BACKOFF_FIRST.saturating_mul(1u32 << self.failures.min(10)).min(BACKOFF_LONGEST);
        self.failures = self.failures.saturating_add(1);
        self.retry_at = Some(now + delay);
    }

    fn succeeded(&mut self) {
        *self = Self::default();
    }
}

/// The file and the totals it should hold. Lives on the writer thread only.
struct UsageLog {
    file: LogFile,
    totals: Totals,
    full_reported: bool,
    reopen: Backoff,
    compaction: Backoff,
}

pub(crate) struct Charge {
    client_id: String,
    window: u64,
    secs: u64,
}

impl Schema for UsageLog {
    type Entry = Charge;
    fn apply(&mut self, batch: Vec<Charge>) {
        self.apply_at(&batch, Instant::now());
    }
}

impl UsageLog {
    /// Opens the log and reads back what it already held.
    fn open(path: PathBuf, now_window: u64) -> io::Result<(Self, Totals)> {
        append_log::prepare_dir(&path)?;
        let usage = Self::replay(&path, now_window)?;
        let log = Self {
            file: LogFile::open(path)?,
            totals: usage.clone(),
            full_reported: false,
            reopen: Backoff::default(),
            compaction: Backoff::default(),
        };
        Ok((log, usage))
    }

    /// The totals, rebuilt from the file.
    ///
    /// **Only the newest window survives**, and a window more than one day ahead of `now_window`
    /// is not the newest, it is a clock that jumped forward when the line was written. Believing it
    /// would discard every real window below it and the relay would give the day away.
    fn replay(path: &Path, now_window: u64) -> io::Result<Totals> {
        let ceiling = now_window.saturating_add(1);
        let entries: Vec<UsageLine> =
            append_log::read_records::<UsageLine>(path)?.into_iter().filter(|entry| entry.w <= ceiling).collect();
        let newest = entries.iter().map(|entry| entry.w).max().unwrap_or(0);

        let mut usage = Totals::new();
        for entry in entries.into_iter().filter(|entry| entry.w == newest) {
            let slot = usage.entry(entry.c).or_insert(WindowUsage { window: newest, seconds: 0 });
            slot.seconds = slot.seconds.saturating_add(entry.s);
        }
        Ok(usage)
    }

    /// Takes a batch: updates the totals, then gets the batch onto the disk with one `fsync`, or
    /// leaves it in the totals for a later rewrite when the file cannot take it.
    fn apply_at(&mut self, batch: &[Charge], now: Instant) {
        let Some(window) = batch.iter().map(|charge| charge.window).max() else { return };
        let mut accepted = Vec::with_capacity(batch.len());
        for charge in batch {
            if !self.totals.contains_key(&charge.client_id) && !self.has_room_for_new_id(window) {
                continue;
            }
            let entry = self
                .totals
                .entry(charge.client_id.clone())
                .or_insert(WindowUsage { window: charge.window, seconds: 0 });
            if entry.window != charge.window {
                *entry = WindowUsage { window: charge.window, seconds: 0 };
            }
            entry.seconds = entry.seconds.saturating_add(charge.secs);
            accepted.push(charge);
        }

        if !self.file.is_open() {
            if self.reopen.ready(now) {
                match self.rewrite(window) {
                    Ok(()) => self.reopen.succeeded(),
                    Err(error) => {
                        warn!(%error, "could not reopen the usage log; charges are kept in memory and it will be retried");
                        self.reopen.failed(now);
                    }
                }
            }
            return;
        }

        let lines = accepted.iter().map(|charge| UsageLine { c: charge.client_id.clone(), w: charge.window, s: charge.secs });
        if let Err(error) = append_log::encode_lines(lines).and_then(|text| self.file.append(&text)) {
            warn!(%error, "could not write to the usage log; charges are kept in memory and it will be rewritten");
            self.file.close();
            self.reopen.failed(now);
            return;
        }

        if self.needs_compaction(window) && self.compaction.ready(now) {
            match self.rewrite(window) {
                Ok(()) => self.compaction.succeeded(),
                Err(error) => {
                    warn!(%error, "could not compact the usage log; it will be tried again later");
                    self.compaction.failed(now);
                }
            }
        }
    }

    /// A new id past the cap is refused outright, after dropping ids from older windows: the
    /// tracker evicts at half this size, so only a flood of fresh ids reaches it.
    fn has_room_for_new_id(&mut self, window: u64) -> bool {
        if self.totals.len() < MAX_MIRRORED_CLIENTS {
            return true;
        }
        self.totals.retain(|_, usage| usage.window == window);
        if self.totals.len() < MAX_MIRRORED_CLIENTS {
            return true;
        }
        if !self.full_reported {
            self.full_reported = true;
            warn!(limit = MAX_MIRRORED_CLIENTS, "the usage log is tracking its maximum of clients; new ones are not recorded");
        }
        false
    }

    fn needs_compaction(&self, window: u64) -> bool {
        if self.file.written() < COMPACT_BYTES {
            return false;
        }
        self.file.written() >= 2 * Self::compacted_size(&self.totals, window)
    }

    /// What the file would weigh after a rewrite, near enough to decide with. The id is counted at
    /// its own length because peers choose it and it can be 256 bytes.
    fn compacted_size(totals: &Totals, window: u64) -> u64 {
        const LINE_OVERHEAD: u64 = 24;
        totals
            .iter()
            .filter(|(_, usage)| usage.window == window && usage.seconds > 0)
            .map(|(id, usage)| LINE_OVERHEAD + id.len() as u64 + usage.seconds.to_string().len() as u64)
            .sum()
    }

    /// Replaces the file with one line per client for `window`.
    fn rewrite(&mut self, window: u64) -> io::Result<()> {
        let lines = self
            .totals
            .iter()
            .filter(|(_, usage)| usage.window == window && usage.seconds > 0)
            .map(|(client_id, usage)| UsageLine { c: client_id.clone(), w: window, s: usage.seconds });
        let body = append_log::encode_lines(lines)?;
        self.file.replace(&body)
    }
}

/// The metering path's end of the writer. Dropping it drains the queue and joins the thread.
///
/// A charge the queue has no room for is coalesced into `overflow` and sent with the next charge
/// or flush, so a burst costs nothing on disk unless the process dies before the queue drains.
pub(crate) struct UsageLogWriter {
    writer: Writer<Charge>,
    overflow: HashMap<(String, u64), u64>,
}

/// A way to wait for the writer without borrowing the tracker's lock. Carries the overflow out
/// with it, so a flush puts every charge made so far on disk.
pub(crate) struct Flusher {
    handle: WriterHandle<Charge>,
    pending: Vec<Charge>,
}

impl Flusher {
    pub fn flush(self) {
        for charge in self.pending {
            if !self.handle.append_blocking(charge) {
                return;
            }
        }
        self.handle.flush();
    }
}

impl UsageLogWriter {
    pub fn open(path: PathBuf, now_window: u64) -> io::Result<(Self, Totals)> {
        Self::open_with_depth(path, now_window, QUEUE_DEPTH)
    }

    fn open_with_depth(path: PathBuf, now_window: u64, depth: usize) -> io::Result<(Self, Totals)> {
        let (log, usage) = UsageLog::open(path, now_window)?;
        let writer = Writer::spawn("usage-log", depth, MAX_BATCH, log)?;
        Ok((Self { writer, overflow: HashMap::new() }, usage))
    }

    /// Queues a charge. False when it had to wait in the overflow (or was refused because the
    /// overflow is full), in which case it is not on its way to the disk yet.
    pub fn charge(&mut self, client_id: &str, window: u64, secs: u64) -> bool {
        let backlog: Vec<_> = self.overflow.drain().collect();
        let mut queued = true;
        for ((client_id, window), secs) in backlog {
            queued &= self.queue_or_hold(Charge { client_id, window, secs });
        }
        queued & self.queue_or_hold(Charge { client_id: client_id.to_owned(), window, secs })
    }

    fn queue_or_hold(&mut self, charge: Charge) -> bool {
        let charge = match self.writer.try_append(charge) {
            Ok(()) => return true,
            Err(NotQueued::Stopped) => return false,
            Err(NotQueued::Full(charge)) => charge,
        };
        let key = (charge.client_id, charge.window);
        if self.overflow.len() < MAX_MIRRORED_CLIENTS || self.overflow.contains_key(&key) {
            let held = self.overflow.entry(key).or_insert(0);
            *held = held.saturating_add(charge.secs);
        }
        false
    }

    pub fn flusher(&mut self) -> Flusher {
        let pending = self
            .overflow
            .drain()
            .map(|((client_id, window), secs)| Charge { client_id, window, secs })
            .collect();
        Flusher { handle: self.writer.handle(), pending }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;

    const WINDOW: u64 = 20_000;

    fn scratch(name: &str) -> PathBuf {
        let path = std::env::temp_dir().join(format!("peeringd-usagelog-{name}-{}", std::process::id()));
        let _ = fs::remove_dir_all(&path);
        path.join("usage.log")
    }

    fn charge(client: &str, secs: u64) -> Charge {
        Charge { client_id: client.into(), window: WINDOW, secs }
    }

    fn read_back(path: &Path) -> Totals {
        UsageLog::replay(path, WINDOW).unwrap()
    }

    #[test]
    fn a_batch_is_written_in_one_go_and_replays() {
        let path = scratch("batch");
        let (mut log, _) = UsageLog::open(path.clone(), WINDOW).unwrap();
        log.apply_at(&[charge("a", 5), charge("a", 7), charge("b", 1)], Instant::now());
        let usage = read_back(&path);
        assert_eq!(usage["a"], WindowUsage { window: WINDOW, seconds: 12 });
        assert_eq!(usage["b"], WindowUsage { window: WINDOW, seconds: 1 });
        let _ = fs::remove_dir_all(path.parent().unwrap());
    }

    #[test]
    fn a_window_more_than_a_day_ahead_is_ignored_on_replay() {
        let path = scratch("future");
        fs::create_dir_all(path.parent().unwrap()).unwrap();
        let text = format!(
            "{{\"c\":\"phone\",\"w\":{WINDOW},\"s\":300}}\n{{\"c\":\"phone\",\"w\":{},\"s\":999}}\n",
            WINDOW + 40
        );
        fs::write(&path, text).unwrap();
        assert_eq!(read_back(&path)["phone"], WindowUsage { window: WINDOW, seconds: 300 });
        let _ = fs::remove_dir_all(path.parent().unwrap());
    }

    #[test]
    fn tomorrows_window_is_still_believed() {
        let path = scratch("tomorrow");
        fs::create_dir_all(path.parent().unwrap()).unwrap();
        fs::write(&path, format!("{{\"c\":\"phone\",\"w\":{},\"s\":60}}\n", WINDOW + 1)).unwrap();
        assert_eq!(read_back(&path)["phone"], WindowUsage { window: WINDOW + 1, seconds: 60 });
        let _ = fs::remove_dir_all(path.parent().unwrap());
    }

    #[test]
    fn a_failed_reopen_keeps_charging_and_is_not_retried_at_once() {
        let path = scratch("reopen");
        let (mut log, _) = UsageLog::open(path.clone(), WINDOW).unwrap();
        let start = Instant::now();
        log.apply_at(&[charge("a", 5)], start);

        log.file.close();
        log.reopen.failed(start);
        log.apply_at(&[charge("a", 10)], start + Duration::from_secs(1));
        assert!(!log.file.is_open(), "inside the delay no reopen is attempted");
        assert_eq!(log.totals["a"].seconds, 15, "and the charge is still counted");
        assert_eq!(read_back(&path)["a"].seconds, 5, "though the file does not have it yet");

        log.apply_at(&[charge("a", 1)], start + BACKOFF_FIRST + Duration::from_secs(1));
        assert!(log.file.is_open());
        assert_eq!(read_back(&path)["a"].seconds, 16, "the rewrite carries everything the file missed");
        let _ = fs::remove_dir_all(path.parent().unwrap());
    }

    #[test]
    fn a_failed_compaction_waits_before_the_next_attempt() {
        let path = scratch("compactfail");
        let (mut log, _) = UsageLog::open(path.clone(), WINDOW).unwrap();
        fs::create_dir(path.with_extension("log.tmp")).unwrap();
        log.file.set_written(COMPACT_BYTES + 1);
        let start = Instant::now();
        log.apply_at(&[charge("a", 5)], start);
        assert!(log.file.is_open(), "the old file is still the one being appended to");
        assert!(!log.compaction.ready(start + Duration::from_secs(1)));

        fs::remove_dir(path.with_extension("log.tmp")).unwrap();
        log.apply_at(&[charge("a", 5)], start + Duration::from_secs(2));
        assert!(log.file.written() > COMPACT_BYTES, "no rewrite was tried inside the delay");

        log.apply_at(&[charge("a", 5)], start + BACKOFF_FIRST + Duration::from_secs(1));
        assert!(log.file.written() < COMPACT_BYTES, "after the delay the rewrite runs");
        assert_eq!(read_back(&path)["a"].seconds, 15);
        let _ = fs::remove_dir_all(path.parent().unwrap());
    }

    #[test]
    fn the_backoff_grows_and_stops_growing() {
        let start = Instant::now();
        let mut backoff = Backoff::default();
        assert!(backoff.ready(start));
        backoff.failed(start);
        assert!(!backoff.ready(start + Duration::from_secs(4)));
        assert!(backoff.ready(start + Duration::from_secs(5)));
        backoff.failed(start);
        assert!(!backoff.ready(start + Duration::from_secs(9)));
        for _ in 0..40 {
            backoff.failed(start);
        }
        assert!(backoff.ready(start + BACKOFF_LONGEST));
        backoff.succeeded();
        assert!(backoff.ready(start));
    }

    #[test]
    fn compaction_is_not_attempted_when_there_is_nothing_to_drop() {
        let path = scratch("nothingtodrop");
        let (mut log, _) = UsageLog::open(path.clone(), WINDOW).unwrap();
        for i in 0..20_000 {
            log.totals.insert(format!("{i:-<200}"), WindowUsage { window: WINDOW, seconds: 60 });
        }
        assert!(UsageLog::compacted_size(&log.totals, WINDOW) > COMPACT_BYTES);
        log.file.set_written(COMPACT_BYTES + 1);
        assert!(!log.needs_compaction(WINDOW));
        let _ = fs::remove_dir_all(path.parent().unwrap());
    }

    #[test]
    fn compaction_is_attempted_when_there_is_something_to_drop() {
        let path = scratch("somethingtodrop");
        let (mut log, _) = UsageLog::open(path.clone(), WINDOW).unwrap();
        log.totals.insert("phone".into(), WindowUsage { window: WINDOW, seconds: 3_600 });
        for i in 0..1_000 {
            log.totals.insert(format!("yesterday-{i}"), WindowUsage { window: WINDOW - 1, seconds: 3_600 });
        }
        log.file.set_written(COMPACT_BYTES + 1);
        assert!(log.needs_compaction(WINDOW));
        let _ = fs::remove_dir_all(path.parent().unwrap());
    }

    #[test]
    fn the_writer_thread_drains_its_queue_when_dropped() {
        let path = scratch("drain");
        let (mut writer, _) = UsageLogWriter::open(path.clone(), WINDOW).unwrap();
        for _ in 0..100 {
            assert!(writer.charge("phone", WINDOW, 2));
        }
        drop(writer);
        assert_eq!(read_back(&path)["phone"].seconds, 200);
        let _ = fs::remove_dir_all(path.parent().unwrap());
    }

    #[test]
    fn flush_waits_until_earlier_charges_are_on_disk() {
        let path = scratch("flush");
        let (mut writer, _) = UsageLogWriter::open(path.clone(), WINDOW).unwrap();
        writer.charge("phone", WINDOW, 9);
        writer.flusher().flush();
        assert_eq!(read_back(&path)["phone"].seconds, 9);
        let _ = fs::remove_dir_all(path.parent().unwrap());
    }

    #[test]
    fn a_new_id_past_the_cap_is_neither_tracked_nor_written() {
        let path = scratch("cap");
        let (mut log, _) = UsageLog::open(path.clone(), WINDOW).unwrap();
        for n in 0..MAX_MIRRORED_CLIENTS {
            log.totals.insert(format!("filler-{n}"), WindowUsage { window: WINDOW, seconds: 1 });
        }
        log.apply_at(&[charge("newcomer", 5), charge("filler-0", 9)], Instant::now());
        assert!(!log.totals.contains_key("newcomer"));
        assert_eq!(log.totals.len(), MAX_MIRRORED_CLIENTS);
        assert_eq!(log.totals["filler-0"].seconds, 10, "an id already tracked is still charged");
        let on_disk = read_back(&path);
        assert!(!on_disk.contains_key("newcomer"), "the file does not grow with ids that were refused");
        assert_eq!(on_disk["filler-0"].seconds, 9);
        let _ = fs::remove_dir_all(path.parent().unwrap());
    }

    #[test]
    fn ids_from_an_older_window_make_room_for_a_new_one() {
        let path = scratch("capold");
        let (mut log, _) = UsageLog::open(path.clone(), WINDOW).unwrap();
        for n in 0..MAX_MIRRORED_CLIENTS {
            log.totals.insert(format!("old-{n}"), WindowUsage { window: WINDOW - 1, seconds: 1 });
        }
        log.apply_at(&[charge("newcomer", 5)], Instant::now());
        assert_eq!(log.totals["newcomer"].seconds, 5);
        let _ = fs::remove_dir_all(path.parent().unwrap());
    }

    #[test]
    fn a_file_in_the_current_format_replays() {
        let path = scratch("format");
        fs::create_dir_all(path.parent().unwrap()).unwrap();
        let text = format!(
            "{{\"c\":\"phone\",\"w\":{WINDOW},\"s\":15}}\n{{\"c\":\"phone\",\"w\":{WINDOW},\"s\":30}}\n{{\"c\":\"\\u0001host\\u0001mac\",\"w\":{WINDOW},\"s\":45}}\n"
        );
        fs::write(&path, text).unwrap();
        let usage = read_back(&path);
        assert_eq!(usage["phone"].seconds, 45);
        assert_eq!(usage["\u{1}host\u{1}mac"].seconds, 45);
        let _ = fs::remove_dir_all(path.parent().unwrap());
    }

    #[test]
    fn charges_a_full_queue_could_not_take_still_reach_the_file_on_flush() {
        let path = scratch("overflow");
        let (mut writer, _) = UsageLogWriter::open_with_depth(path.clone(), WINDOW, 1).unwrap();
        for _ in 0..500 {
            writer.charge("phone", WINDOW, 2);
        }
        writer.flusher().flush();
        assert_eq!(read_back(&path)["phone"].seconds, 1000);
        let _ = fs::remove_dir_all(path.parent().unwrap());
    }
}
