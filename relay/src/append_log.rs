//! The one append-only JSON-lines file every persistent store is built on.
//!
//! A store is a schema over this: its own line type, its own replay, its own compaction rule. What
//! is shared lives here: reading a file back (a line that will not parse costs that line, not the
//! file, which is the machine that died mid-append), appending with an `fsync`, replacing the file
//! through a temporary and a rename, and a writer thread that owns the file so that nothing on the
//! async runtime ever waits for the disk.

use std::fs::{self, File, OpenOptions};
use std::io::{self, Write};
use std::path::{Path, PathBuf};
use std::sync::mpsc::{self, Receiver, SyncSender, TrySendError};
use std::thread::{self, JoinHandle};

use serde::Serialize;
use serde::de::DeserializeOwned;

/// Creates the directory a store lives in. The likeliest reason a configured path does not exist
/// yet is that the operator has just written the line into the environment file.
pub(crate) fn prepare_dir(path: &Path) -> io::Result<()> {
    match path.parent().filter(|parent| !parent.as_os_str().is_empty()) {
        Some(parent) => fs::create_dir_all(parent),
        None => Ok(()),
    }
}

/// Every line of the file that parses as `T`, in order. A missing file is an empty store.
pub(crate) fn read_records<T: DeserializeOwned>(path: &Path) -> io::Result<Vec<T>> {
    let text = match fs::read_to_string(path) {
        Ok(text) => text,
        Err(error) if error.kind() == io::ErrorKind::NotFound => return Ok(Vec::new()),
        Err(error) => return Err(error),
    };
    Ok(text.lines().filter_map(|line| serde_json::from_str(line).ok()).collect())
}

/// One JSON object per line, each ending in a newline.
pub(crate) fn encode_lines<T: Serialize>(records: impl IntoIterator<Item = T>) -> io::Result<String> {
    let mut text = String::new();
    for record in records {
        text.push_str(&serde_json::to_string(&record).map_err(io::Error::other)?);
        text.push('\n');
    }
    Ok(text)
}

/// The file itself, owned by one writer thread.
pub(crate) struct LogFile {
    path: PathBuf,
    /// Absent when the last attempt to write, replace or reopen it failed.
    file: Option<File>,
    /// Bytes in the file, so compaction can be decided without asking the filesystem.
    written: u64,
}

impl LogFile {
    pub fn open(path: PathBuf) -> io::Result<Self> {
        let mut log = Self::closed(path);
        log.reopen()?;
        Ok(log)
    }

    /// A handle that has no file yet; the first `reopen` gives it one.
    pub fn closed(path: PathBuf) -> Self {
        Self { path, file: None, written: 0 }
    }

    pub fn is_open(&self) -> bool {
        self.file.is_some()
    }

    pub fn written(&self) -> u64 {
        self.written
    }

    #[cfg(test)]
    pub fn set_written(&mut self, written: u64) {
        self.written = written;
    }

    pub fn close(&mut self) {
        self.file = None;
    }

    pub fn reopen(&mut self) -> io::Result<()> {
        self.file = None;
        let file = OpenOptions::new().create(true).append(true).open(&self.path)?;
        self.written = file.metadata().map(|meta| meta.len()).unwrap_or(0);
        self.file = Some(file);
        Ok(())
    }

    /// Appends `text` and syncs it. A failure closes the handle, so the caller decides when to
    /// reopen rather than writing again at once into whatever just failed.
    pub fn append(&mut self, text: &str) -> io::Result<()> {
        if text.is_empty() {
            return Ok(());
        }
        let Some(file) = self.file.as_mut() else { return Err(io::Error::other("the log file is not open")) };
        let result = file.write_all(text.as_bytes()).and_then(|()| file.sync_data());
        match result {
            Ok(()) => {
                self.written += text.len() as u64;
                Ok(())
            }
            Err(error) => {
                self.file = None;
                Err(error)
            }
        }
    }

    /// Replaces the file with `body` through a temporary file and a rename, so a crash leaves the
    /// old file whole.
    ///
    /// After the rename the old handle points at an unlinked file, where appends succeed and are
    /// never seen again, so the handle is dropped before reopening: a failed reopen leaves no
    /// handle rather than that one.
    pub fn replace(&mut self, body: &str) -> io::Result<()> {
        let mut temporary = self.path.as_os_str().to_owned();
        temporary.push(".tmp");
        let temporary = PathBuf::from(temporary);
        let staged = File::create(&temporary)
            .and_then(|mut file| file.write_all(body.as_bytes()).and_then(|()| file.sync_all()))
            .and_then(|()| fs::rename(&temporary, &self.path));
        if let Err(error) = staged {
            let _ = fs::remove_file(&temporary);
            return Err(error);
        }
        self.reopen()
    }
}

/// What a store does with a batch of entries on the writer thread.
pub(crate) trait Schema: Send + 'static {
    type Entry: Send + 'static;
    fn apply(&mut self, batch: Vec<Self::Entry>);
}

enum Message<E> {
    Entry(E),
    Flush(SyncSender<()>),
    Shutdown,
}

/// A cheap handle to the writer's queue, for waiting on it without holding a store's lock.
pub(crate) struct WriterHandle<E>(SyncSender<Message<E>>);

impl<E> WriterHandle<E> {
    /// Queues `entry`, waiting for room. Only for shutdown and flush paths, never the hot path.
    pub fn append_blocking(&self, entry: E) -> bool {
        self.0.send(Message::Entry(entry)).is_ok()
    }

    /// Waits until everything queued before this call has been applied.
    pub fn flush(&self) {
        let (reply, done) = mpsc::sync_channel(1);
        if self.0.send(Message::Flush(reply)).is_ok() {
            let _ = done.recv();
        }
    }
}

/// Why an entry was not queued. Either way it holds in the store's memory only.
#[derive(Debug, PartialEq, Eq)]
pub(crate) enum NotQueued<E> {
    Full(E),
    Stopped,
}

/// The thread that owns a store's file. Dropping it drains the queue and joins the thread.
pub(crate) struct Writer<E> {
    queue: SyncSender<Message<E>>,
    thread: Option<JoinHandle<()>>,
}

impl<E: Send + 'static> Writer<E> {
    pub fn spawn<S: Schema<Entry = E>>(name: &str, depth: usize, max_batch: usize, schema: S) -> io::Result<Self> {
        let (queue, messages) = mpsc::sync_channel(depth);
        let thread = thread::Builder::new()
            .name(name.into())
            .spawn(move || run(schema, messages, max_batch.max(1)))?;
        Ok(Self { queue, thread: Some(thread) })
    }

    pub fn try_append(&self, entry: E) -> Result<(), NotQueued<E>> {
        match self.queue.try_send(Message::Entry(entry)) {
            Ok(()) => Ok(()),
            Err(TrySendError::Full(Message::Entry(entry))) => Err(NotQueued::Full(entry)),
            Err(_) => Err(NotQueued::Stopped),
        }
    }

    pub fn handle(&self) -> WriterHandle<E> {
        WriterHandle(self.queue.clone())
    }

    pub fn flush(&self) {
        self.handle().flush();
    }
}

impl<E> Drop for Writer<E> {
    fn drop(&mut self) {
        let _ = self.queue.send(Message::Shutdown);
        if let Some(thread) = self.thread.take() {
            let _ = thread.join();
        }
    }
}

fn run<S: Schema>(mut schema: S, messages: Receiver<Message<S::Entry>>, max_batch: usize) {
    loop {
        let Ok(first) = messages.recv() else { return };
        let mut entries = Vec::new();
        let mut flushes = Vec::new();
        let mut stop = false;
        let mut next = Some(first);
        while let Some(message) = next.take() {
            match message {
                Message::Entry(entry) => entries.push(entry),
                Message::Flush(reply) => flushes.push(reply),
                Message::Shutdown => {
                    stop = true;
                    break;
                }
            }
            if entries.len() < max_batch {
                next = messages.try_recv().ok();
            }
        }
        if !entries.is_empty() {
            schema.apply(entries);
        }
        for reply in flushes {
            let _ = reply.send(());
        }
        if stop {
            return;
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde::Deserialize;

    #[derive(Serialize, Deserialize, Debug, PartialEq)]
    struct Line {
        n: u32,
    }

    struct Lines(LogFile);

    impl Schema for Lines {
        type Entry = u32;
        fn apply(&mut self, batch: Vec<u32>) {
            let text = encode_lines(batch.into_iter().map(|n| Line { n })).unwrap();
            self.0.append(&text).unwrap();
        }
    }

    fn scratch(name: &str) -> PathBuf {
        let dir = std::env::temp_dir().join(format!("peeringd-appendlog-{name}-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        dir.join("store.jsonl")
    }

    #[test]
    fn a_torn_line_is_skipped_and_a_missing_file_is_empty() {
        let path = scratch("torn");
        assert!(read_records::<Line>(&path).unwrap().is_empty());
        prepare_dir(&path).unwrap();
        fs::write(&path, "{\"n\":1}\n{\"n\":\n{\"n\":3}\n").unwrap();
        assert_eq!(read_records::<Line>(&path).unwrap(), vec![Line { n: 1 }, Line { n: 3 }]);
        let _ = fs::remove_dir_all(path.parent().unwrap());
    }

    #[test]
    fn replace_swaps_the_file_and_later_appends_land_in_the_new_one() {
        let path = scratch("replace");
        prepare_dir(&path).unwrap();
        let mut file = LogFile::open(path.clone()).unwrap();
        file.append("{\"n\":1}\n{\"n\":2}\n").unwrap();
        file.replace("{\"n\":9}\n").unwrap();
        file.append("{\"n\":10}\n").unwrap();
        assert_eq!(read_records::<Line>(&path).unwrap(), vec![Line { n: 9 }, Line { n: 10 }]);
        assert_eq!(file.written(), 17);
        let _ = fs::remove_dir_all(path.parent().unwrap());
    }

    #[test]
    fn the_writer_applies_everything_before_a_flush_returns_and_drains_on_drop() {
        let path = scratch("writer");
        prepare_dir(&path).unwrap();
        let writer = Writer::spawn("test-log", 4, 2, Lines(LogFile::open(path.clone()).unwrap())).unwrap();
        let handle = writer.handle();
        for n in 0..10 {
            assert!(handle.append_blocking(n));
        }
        writer.flush();
        assert_eq!(read_records::<Line>(&path).unwrap().len(), 10);
        let _ = writer.try_append(10);
        drop(writer);
        assert_eq!(read_records::<Line>(&path).unwrap().len(), 11);
        assert!(!handle.append_blocking(11), "a stopped writer refuses rather than hangs");
        let _ = fs::remove_dir_all(path.parent().unwrap());
    }
}
