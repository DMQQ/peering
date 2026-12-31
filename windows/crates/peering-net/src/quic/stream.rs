//! One QUIC connection as a byte pipe of encoded frames: reading yields what the peer sent, writing takes framed bytes and
//! routes each frame to the stream or datagram its kind belongs on.

use std::io;
use std::pin::Pin;
use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::{Arc, Mutex};
use std::task::{Context, Poll, Waker};

use peering_core::ports::link::{LinkControl, LinkReading};
use peering_quic::listener::{ConnectionKey, RelayRoute};
use peering_wire::framing::{Frame, FrameDecoder};
use tokio::io::{AsyncRead, AsyncWrite, ReadBuf};
use tokio::sync::{mpsc, oneshot};

/// What a stream asks the driver to do.
pub(super) enum Command {
    /// Start delivering frames. Until then the listener holds what arrives, within its limits.
    Attach(ConnectionKey),
    Send(ConnectionKey, Frame),
    Close(ConnectionKey),
    /// Close every connection, and say when the packets that tell the phones have left.
    CloseAll(oneshot::Sender<()>),
    /// Wait behind this relay allocation as well.
    AttachRelay(RelayRoute),
    SetParity(ConnectionKey, usize),
    /// The peer proved who it is: lift the cap on the frames its streams may carry.
    LiftFrameLimit(ConnectionKey),
}

/// A writer is held back once this much is queued and not yet taken by quiche, so a slow path pushes back on the sender
/// instead of growing a queue.
pub(super) const MAX_UNSENT_BYTES: usize = 8 * 1024 * 1024;

/// Shared between a stream and the driver: how much the path has not taken, and who to wake when it takes some.
#[derive(Default)]
pub(super) struct Flow {
    unsent: AtomicUsize,
    waiting: Mutex<Option<Waker>>,
    reading: Mutex<Option<LinkReading>>,
}

impl Flow {
    pub(super) fn set_reading(&self, reading: Option<LinkReading>) {
        *self.reading.lock().unwrap_or_else(std::sync::PoisonError::into_inner) = reading;
    }

    pub(super) fn reading(&self) -> Option<LinkReading> {
        *self.reading.lock().unwrap_or_else(std::sync::PoisonError::into_inner)
    }

    pub(super) fn set_unsent(&self, bytes: usize) {
        self.unsent.store(bytes, Ordering::Release);
        if bytes <= MAX_UNSENT_BYTES / 2 {
            if let Some(waker) = self.waiting.lock().unwrap_or_else(std::sync::PoisonError::into_inner).take() {
                waker.wake();
            }
        }
    }

    fn blocked(&self, waker: &Waker) -> bool {
        if self.unsent.load(Ordering::Acquire) <= MAX_UNSENT_BYTES {
            return false;
        }
        *self.waiting.lock().unwrap_or_else(std::sync::PoisonError::into_inner) = Some(waker.clone());
        // The driver may have drained between the check and the registration.
        self.unsent.load(Ordering::Acquire) > MAX_UNSENT_BYTES
    }
}

pub struct QuicStream {
    key: ConnectionKey,
    incoming: mpsc::UnboundedReceiver<Vec<u8>>,
    leftover: Vec<u8>,
    commands: mpsc::UnboundedSender<Command>,
    attached: bool,
    decoder: FrameDecoder,
    flow: Arc<Flow>,
    closed: bool,
}

impl QuicStream {
    pub(super) fn new(key: ConnectionKey, incoming: mpsc::UnboundedReceiver<Vec<u8>>, commands: mpsc::UnboundedSender<Command>, flow: Arc<Flow>) -> Self {
        Self { key, incoming, leftover: Vec::new(), commands, attached: false, decoder: FrameDecoder::new(), flow, closed: false }
    }

    fn close_once(&mut self) {
        if !self.closed {
            self.closed = true;
            let _ = self.commands.send(Command::Close(self.key));
        }
    }
}

impl AsyncRead for QuicStream {
    fn poll_read(mut self: Pin<&mut Self>, context: &mut Context<'_>, buffer: &mut ReadBuf<'_>) -> Poll<io::Result<()>> {
        let this = &mut *self;
        if !this.attached {
            this.attached = true;
            let _ = this.commands.send(Command::Attach(this.key));
        }
        if this.leftover.is_empty() {
            match this.incoming.poll_recv(context) {
                Poll::Ready(Some(bytes)) => this.leftover = bytes,
                Poll::Ready(None) => return Poll::Ready(Ok(())),
                Poll::Pending => return Poll::Pending,
            }
        }
        let count = this.leftover.len().min(buffer.remaining());
        buffer.put_slice(&this.leftover[..count]);
        this.leftover.drain(..count);
        Poll::Ready(Ok(()))
    }
}

impl AsyncWrite for QuicStream {
    fn poll_write(mut self: Pin<&mut Self>, context: &mut Context<'_>, bytes: &[u8]) -> Poll<io::Result<usize>> {
        let this = &mut *self;
        if this.closed {
            return Poll::Ready(Err(io::ErrorKind::BrokenPipe.into()));
        }
        if this.flow.blocked(context.waker()) {
            return Poll::Pending;
        }
        this.decoder.push(bytes);
        loop {
            match this.decoder.next_frame() {
                Ok(Some(frame)) => {
                    if this.commands.send(Command::Send(this.key, frame)).is_err() {
                        return Poll::Ready(Err(io::ErrorKind::BrokenPipe.into()));
                    }
                }
                Ok(None) => return Poll::Ready(Ok(bytes.len())),
                Err(error) => return Poll::Ready(Err(io::Error::new(io::ErrorKind::InvalidData, error))),
            }
        }
    }

    fn poll_flush(self: Pin<&mut Self>, _context: &mut Context<'_>) -> Poll<io::Result<()>> {
        Poll::Ready(Ok(()))
    }

    fn poll_shutdown(mut self: Pin<&mut Self>, _context: &mut Context<'_>) -> Poll<io::Result<()>> {
        self.close_once();
        Poll::Ready(Ok(()))
    }
}

impl Drop for QuicStream {
    fn drop(&mut self) {
        self.close_once();
    }
}

/// The host's handle on the connection under a session: its measurements, and the parity its picture is sent with.
pub(super) struct QuicLink {
    pub(super) key: ConnectionKey,
    pub(super) flow: Arc<Flow>,
    pub(super) commands: mpsc::UnboundedSender<Command>,
}

impl LinkControl for QuicLink {
    fn reading(&self) -> Option<LinkReading> {
        self.flow.reading()
    }

    fn set_parity_group(&self, group: usize) {
        let _ = self.commands.send(Command::SetParity(self.key, group));
    }

    fn prove_peer(&self) {
        let _ = self.commands.send(Command::LiftFrameLimit(self.key));
    }
}
