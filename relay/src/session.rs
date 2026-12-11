//! Sessions: the pairing of one phone with one Mac, and the rendezvous that lets two connections
//! that both travelled outbound find each other.
//!
//! **A session is an address, not an authorization.** Everything here exists to answer "which two
//! endpoints belong together", and nothing here decides whether they are *allowed* to talk. That
//! decision is made by the two ends themselves, in the TLS handshake and the pin that follows it,
//! and it is the only reason this relay can be a dumb forwarder without being a security hole.
//!
//! A direct consequence, and one worth being explicit about: the control token is not a secret.
//! It has to be presented in the clear before TLS starts, because TLS is what it is carrying. All
//! it does is claim a place in a splice; someone who steals it gets a connection that fails its
//! handshake.
//!
//! The video tokens are the same kind of thing, and the shared video socket makes that visible
//! rather than theoretical: a video token is the prefix of every datagram it sends, in the clear,
//! on a port that anyone can reach. Someone who reads one can claim the slot it names and redirect
//! or stop the video that was going to that end. They cannot read a frame of it, and they cannot
//! forge one: the payload is sealed with a key this process was never told, and the tag is not
//! ours to check. A token is a claim on a place in the forward, never a key to what passes through
//! it, and if that ever stops being true, this file is where the mistake will be.

use std::collections::HashMap;
use std::sync::Arc;
use std::time::{Duration, Instant};

use rand::Rng;
use tokio::net::TcpStream;
use tokio::sync::{mpsc, oneshot, Mutex};

use tracing::info;

use crate::limits::Permit;
use crate::quota::{Account, Meter};
use crate::protocol::ServerMessage;
use crate::redact::tag;

mod metering;
use metering::{Observed, Tick};
mod peer_address;
mod routes;
pub use routes::{Heard, Routed, SessionId, VideoRoutes, VideoUsage};

/// A 128-bit addressing hint. See the module comment for what it is and is not.
pub type Token = [u8; 16];

pub fn new_token() -> Token {
    let mut token = [0u8; 16];
    rand::rng().fill(&mut token);
    token
}

/// What happened when a connection presented its control token.
pub enum Join {
    /// First to arrive. This side keeps its own stream and waits for the peer's, so it ends up
    /// holding both halves and owns the splice.
    Waiting {
        mine: TcpStream,
        peer: oneshot::Receiver<TcpStream>,
    },

    /// Second to arrive. Our stream has been handed to the side that got here first, and this task
    /// is finished, the connection lives on in theirs.
    HandedOver,
}

/// The two control connections of a session, as they arrive.
#[derive(Default)]
struct ControlPairing {
    waiting: Option<oneshot::Sender<TcpStream>>,
    /// Whether both halves have ever been present.
    ///
    /// **A control token is meant to be presented once by each side, and this is what makes that
    /// true.** The waiting slot empties again as soon as a pair has been joined, so without this a
    /// third connection presenting the same token became a fresh waiter and a fourth was spliced to
    /// it: whoever learned a token could sit in the middle of a live session, lock the real end out
    /// of its own splice, and have a second splice charged to the account the token belongs to.
    /// Reading the traffic was never possible, which is why this is about availability and
    /// accounting rather than about the session's contents.
    paired: bool,
}

/// Slot 0. The phone.
pub const CLIENT_SLOT: usize = 0;
/// Slot 1. The Mac.
pub const HOST_SLOT: usize = 1;

/// A UDP meter's final charge, worked out under the registry lock and paid after it is released,
/// so ending a session never charges quota while holding the lock.
struct Settlement {
    meter: Meter,
    last: Instant,
}

impl Settlement {
    /// Ends the meter at the last datagram and charges up to there, so neither removal nor a splice
    /// taking over bills the time after it.
    fn take(routes: &VideoRoutes, session: &mut Session) -> Option<Self> {
        let meter = session.datagram_meter.take()?;
        let last = session.last_datagram.max(routes.heard(&session.video_tokens).last)?;
        Some(Self { meter, last })
    }

    fn pay(mut self) {
        self.meter.stop_at(self.last);
        self.meter.charge_through(self.last);
    }
}

fn pay_all(settlements: impl IntoIterator<Item = Option<Settlement>>) {
    settlements.into_iter().flatten().for_each(Settlement::pay);
}

fn send_ended(notice: Option<mpsc::Sender<ServerMessage>>, reason: &str) {
    if let Some(notice) = notice {
        let _ = notice.try_send(ServerMessage::SessionEnded { reason: reason.to_string() });
    }
}

/// A session, handed out when a phone asks for a Mac.
pub struct Allocated {
    pub control_token: Token,
    /// One per end, indexed by slot, see [`VideoRoutes`]. The two are deliberately different, and
    /// both are already in the routing table by the time this is handed out.
    pub video_tokens: [Token; 2],
}

struct Session {
    host_id: String,
    client_id: String,
    /// Who this session's relay time is charged to, and on what terms.
    ///
    /// **Here for the same reason `client_id` is**: the splice runs in `tcp_relay`, which by then
    /// holds a control token and two sockets and nothing else, so what it needs to meter the
    /// connection has to travel with the session and be handed over when the token is. See
    /// `quota::Account`.
    account: Account,
    /// Kept so the session's routes can be retired when it ends. The table itself is the only place
    /// that knows where the ends are; this is the key to it.
    video_tokens: [Token; 2],
    control: ControlPairing,
    last_activity: Instant,
    /// Charges a session carried only over UDP; `None` until both ends have been heard, and again
    /// once a control splice pairs, which meters the session from then on.
    datagram_meter: Option<Meter>,
    /// The latest datagram seen by a meter tick, kept because the routes can be reaped before the
    /// session is, and the final charge must stop at the last datagram rather than at removal.
    last_datagram: Option<Instant>,
    /// The allocating address's slot for a session nobody has joined; given back when both control
    /// ends arrive or the session goes.
    unspliced: Option<Permit>,
    /// Where to tell the Mac this session was ended for a spent allowance; set only for a Mac that
    /// said it reads the notice.
    host_notice: Option<mpsc::Sender<ServerMessage>>,
}

struct Inner {
    sessions: HashMap<Token, Session>,
    /// See `Settings::max_sessions`. Carried here rather than passed to every `allocate` so that the
    /// ceiling cannot be forgotten by one caller and not another.
    max_sessions: usize,
}

/// The default is "no ceiling", which is what every test that is not about the ceiling wants. It is
/// deliberately not what the binary uses: `Registry::new` takes the number, and `main` takes it from
/// the environment.
impl Default for Inner {
    fn default() -> Self {
        Self {
            sessions: HashMap::new(),
            max_sessions: usize::MAX,
        }
    }
}

pub struct Registry {
    inner: Mutex<Inner>,
    /// The video routing table, shared with the task that owns the relay's one video socket.
    ///
    /// Held here rather than beside that socket because a session *is* what a route belongs to: the
    /// tokens are minted in `allocate` and the routes are retired wherever the session ends. Held
    /// as an `Arc` and locked with a `std::sync::Mutex` inside, so the datagram path never waits on
    /// this registry's own lock, see [`VideoRoutes`].
    ///
    /// **Lock order, if anyone ever takes both: this one first, always.** Nothing on the datagram
    /// path takes this lock at all, so the two cannot deadlock; the rule is here so that stays true.
    routes: Arc<VideoRoutes>,
}

impl Default for Registry {
    fn default() -> Self {
        Self::new(usize::MAX)
    }
}

impl Registry {
    /// A registry that will not hand out more than `max_sessions` at once.
    ///
    /// The number is a parameter rather than a constant because it belongs to the deployment rather
    /// than to this module: the binary passes `PEERINGD_MAX_SESSIONS`, and a test that does not
    /// care passes `usize::MAX`. See `Settings::max_sessions` for why there is a ceiling at all.
    pub fn new(max_sessions: usize) -> Self {
        Self {
            inner: Mutex::new(Inner {
                max_sessions,
                ..Inner::default()
            }),
            routes: Arc::new(VideoRoutes::new()),
        }
    }

    /// The video routing table, for the task that owns the relay's one socket.
    pub fn routes(&self) -> Arc<VideoRoutes> {
        Arc::clone(&self.routes)
    }

    /// Mints a session between a phone and a Mac, and opens its video routes.
    ///
    /// Any previous session for the same pair is dropped first. One phone talks to one Mac, so two
    /// live sessions for the same pair is always a reconnect that did not clean up rather than
    /// something to support, and without this, a phone reconnecting in a loop would accumulate a
    /// session per attempt until the sweep caught up.
    ///
    /// Dropping the old session drops its rendezvous channel, which is how the connection still
    /// waiting in it learns to give up.
    ///
    /// `account` is what the session will be metered on, resolved by the caller from the plan
    /// `storekit` decided: this module knows nothing about plans or money, and takes what it is
    /// given. It is dropped with a superseded session, and a splice that is already running holds a
    /// copy of it, which is why replacing a session does not stop the one it replaced from being
    /// charged for as long as it lasts.
    /// **`None` means the relay is at its ceiling**, and the caller has to say so rather than
    /// pretend a session exists. See `Settings::max_sessions` for what that ceiling is for.
    pub async fn allocate(
        &self,
        host_id: &str,
        client_id: &str,
        account: Account,
    ) -> Option<Allocated> {
        self.allocate_guarded(host_id, client_id, account, None).await
    }

    /// `allocate`, holding `unspliced` against the session until its control ends have joined.
    pub async fn allocate_guarded(
        &self,
        host_id: &str,
        client_id: &str,
        account: Account,
        unspliced: Option<Permit>,
    ) -> Option<Allocated> {
        let control_token = new_token();
        let video_tokens = [new_token(), new_token()];

        let mut inner = self.inner.lock().await;

        // Superseded sessions are collected rather than merely dropped: their video routes have to
        // leave the table with them, and there is no `Drop` on a route that would do it.
        let superseded: Vec<Token> = inner
            .sessions
            .iter()
            .filter(|(_, session)| session.host_id == host_id && session.client_id == client_id)
            .map(|(token, _)| *token)
            .collect();
        let retired: Vec<Session> =
            superseded.iter().filter_map(|token| inner.sessions.remove(token)).collect();

        // **After the retain, not before it.** A phone reconnecting to a Mac it already has a
        // session with is not asking for a new one, and refusing it because the relay happens to be
        // full would strand the one session it does not need a second of.
        if inner.sessions.len() >= inner.max_sessions {
            return None;
        }

        inner.sessions.insert(
            control_token,
            Session {
                host_id: host_id.to_string(),
                client_id: client_id.to_string(),
                account,
                video_tokens,
                control: ControlPairing::default(),
                last_activity: Instant::now(),
                datagram_meter: None,
                last_datagram: None,
                unspliced,
                host_notice: None,
            },
        );

        // Opened and retired under the same lock as the session itself, so the table and the
        // registry can never be seen disagreeing. Doing it after the lock would leave a window in
        // which two allocations for one pair could have the loser open routes the winner had
        // already closed, and a route nothing will ever retire is exactly the leak this is for.
        self.routes.open(&video_tokens);
        let settlements: Vec<_> = retired.into_iter().map(|session| self.retire(session).1).collect();
        drop(inner);
        pay_all(settlements);

        Some(Allocated {
            control_token,
            video_tokens,
        })
    }

    /// Presents a control token, and either waits for the peer or hands this stream over to
    /// whoever is already waiting.
    pub async fn join_control(&self, token: &Token, mine: TcpStream) -> Option<Join> {
        let mut inner = self.inner.lock().await;
        let session = inner.sessions.get_mut(token)?;

        // A token that has already been presented by both ends is spent. `None` rather than a
        // refusal of some kind, because a caller cannot tell a probe from an owner and a caller
        // that learns nothing is the right answer to both: the connection is closed without a
        // reply, which is what the caller does with `None` already.
        if session.control.paired {
            return None;
        }
        session.last_activity = Instant::now();

        // `mine` is moved into the channel in one arm and kept in the other. That is the whole
        // reason `Waiting` carries it back out: whoever waits has to splice, and splicing needs
        // both halves.
        let waiting = session.control.waiting.take();
        let (join, settlement) = match waiting {
            Some(peer) => {
                session.control.paired = true;
                let settlement = Settlement::take(&self.routes, session);
                session.unspliced = None;
                let _ = peer.send(mine);
                (Join::HandedOver, settlement)
            }
            None => {
                let (tx, rx) = oneshot::channel();
                session.control.waiting = Some(tx);
                (Join::Waiting { mine, peer: rx }, None)
            }
        };
        drop(inner);
        pay_all([settlement]);
        Some(join)
    }

    /// Discards a session. Called when a splice ends, so a token cannot be presented twice, and by
    /// the sweep for sessions that never completed.
    ///
    /// Retires the session's video routes with it. A session that is gone but still routable is a
    /// token that forwards for a phone that has hung up, and on the shared socket there is no
    /// socket closing behind it to make that harmless.
    pub async fn release(&self, token: &Token) -> Option<VideoUsage> {
        let session = self.inner.lock().await.sessions.remove(token)?;
        let (usage, settlement) = self.retire(session);
        pay_all([settlement]);
        Some(usage)
    }

    pub async fn set_host_notice(&self, token: &Token, notice: mpsc::Sender<ServerMessage>) {
        if let Some(session) = self.inner.lock().await.sessions.get_mut(token) {
            session.host_notice = Some(notice);
        }
    }

    /// Tells the Mac a session is over, if it asked to be told. Never waits: a Mac whose queue is
    /// full learns from its own silence limit instead.
    pub async fn notify_ended(&self, token: &Token, reason: &str) {
        let notice = self.inner.lock().await.sessions.get(token).and_then(|session| session.host_notice.clone());
        send_ended(notice, reason);
    }

    /// Takes a session's routes out of the table, working out its UDP meter's final charge first.
    /// The caller pays it once the registry lock is released.
    fn retire(&self, mut session: Session) -> (VideoUsage, Option<Settlement>) {
        let settlement = Settlement::take(&self.routes, &mut session);
        (self.routes.close(&session.video_tokens), settlement)
    }

    /// Charges every session that has no running splice for the UDP datagrams it carried, and ends
    /// any whose plan has spent its allowance by closing its routes. Returns how many were ended.
    ///
    /// Called on the quota's charge period. The rules are in `metering`. Decisions are taken under
    /// the registry lock; quota is charged and Macs are told with the lock released.
    pub async fn meter_datagrams(&self) -> usize {
        let charges = self.plan_datagram_charges().await;
        let charged: Vec<(Token, Meter, bool)> = charges
            .into_iter()
            .map(|(token, mut meter, through)| {
                let spent = metering::is_spent(meter.charge_through(through));
                (token, meter, spent)
            })
            .collect();

        let mut settlements = Vec::new();
        let mut ended = Vec::new();
        {
            let mut inner = self.inner.lock().await;
            for (token, meter, spent) in charged {
                // Gone while it was charged: the charge already reached its last datagram.
                let Some(session) = inner.sessions.get_mut(&token) else { continue };
                session.datagram_meter = Some(meter);
                if session.control.paired {
                    // A splice took over while the meter was out of the session; settle as the
                    // join would have.
                    settlements.push(Settlement::take(&self.routes, session));
                } else if spent {
                    let Some(session) = inner.sessions.remove(&token) else { continue };
                    ended.push((session.client_id.clone(), session.host_notice.clone()));
                    settlements.push(self.retire(session).1);
                }
            }
        }
        pay_all(settlements);
        for (client_id, notice) in &ended {
            info!(
                client_id = %tag(client_id),
                "session ended: the plan's relay allowance for this window is spent (UDP only)"
            );
            send_ended(notice.clone(), "quota");
        }
        ended.len()
    }

    /// Under the lock: which sessions to charge and up to when. Each meter is taken out of its
    /// session while it is charged and put back afterwards.
    async fn plan_datagram_charges(&self) -> Vec<(Token, Meter, Instant)> {
        let mut inner = self.inner.lock().await;
        let mut charges = Vec::new();
        for (token, session) in inner.sessions.iter_mut() {
            let observed = Observed {
                paired: session.control.paired,
                metered: session.datagram_meter.is_some(),
                last_datagram: session.last_datagram,
                heard: self.routes.heard(&session.video_tokens),
            };
            match metering::tick(observed) {
                Tick::Skip { last_datagram } => session.last_datagram = last_datagram,
                Tick::Charge { start_at, through } => {
                    session.last_datagram = Some(through);
                    let meter = match start_at {
                        Some(started) => Some(session.account.clone().start_at(started)),
                        None => session.datagram_meter.take(),
                    };
                    if let Some(meter) = meter {
                        charges.push((*token, meter, through));
                    }
                }
            }
        }
        charges
    }

    /// Says that a session's own splice is still running.
    ///
    /// **The clock this replaces was the bug.** Activity used to be refreshed only by
    /// ``join_control``, which happens once, when both ends present their token and the splice
    /// starts. Nothing refreshed it afterwards, so a session that was working perfectly was
    /// indistinguishable from an abandoned one for the sweep's purposes: at the TTL, which is five
    /// minutes by default and thirty seconds of sweep apart, the session was retired and its video
    /// routes closed. The picture stopped while the control connection carried on, because the
    /// splice holds its two streams directly rather than through the registry. A relayed session
    /// therefore lost its video five minutes in, every time, and nothing in the log said why.
    ///
    /// Called from the splice's own meter tick, which is the only thing that knows the session is
    /// still doing work. A session nobody ever joined is not touched by anything and is still
    /// swept, which is what the sweep is for.
    pub async fn touch(&self, token: &Token) {
        let mut inner = self.inner.lock().await;
        if let Some(session) = inner.sessions.get_mut(token) {
            session.last_activity = Instant::now();
        }
    }

    /// Drops sessions with no activity for `ttl`, returning how many went. A datagram on either of
    /// a session's routes is activity, so a session carried only over UDP lives as long as it talks.
    pub async fn sweep(&self, ttl: Duration) -> usize {
        self.sweep_at(Instant::now(), ttl).await
    }

    async fn sweep_at(&self, now: Instant, ttl: Duration) -> usize {
        let mut inner = self.inner.lock().await;
        let expired: Vec<Token> = inner
            .sessions
            .iter()
            .filter(|(_, session)| {
                let heard = self.routes.heard(&session.video_tokens).last;
                let last = heard.map_or(session.last_activity, |at| at.max(session.last_activity));
                now.saturating_duration_since(last) >= ttl
            })
            .map(|(token, _)| *token)
            .collect();

        let settlements: Vec<_> = expired
            .iter()
            .filter_map(|token| inner.sessions.remove(token))
            .map(|session| self.retire(session).1)
            .collect();
        drop(inner);
        pay_all(settlements);
        expired.len()
    }

    pub async fn len(&self) -> usize {
        self.inner.lock().await.sessions.len()
    }

    pub async fn is_empty(&self) -> bool {
        self.len().await == 0
    }

    /// For tests and logs: the client's video token belonging to a control token.
    pub async fn video_token_for(&self, token: &Token) -> Option<Token> {
        self.inner
            .lock()
            .await
            .sessions
            .get(token)
            .map(|session| session.video_tokens[CLIENT_SLOT])
    }

    /// What a control token's session is metered on, for the TCP relay to charge as it splices.
    ///
    /// **A copy rather than a borrow**, and the reason is the sweep: a session can leave this table
    /// while its splice is still running, and a meter that had reached back into the registry for
    /// its terms would find them gone and stop charging. What the splice needs is settled when the
    /// session is allocated, so this hands over a clone of exactly that and nothing later can
    /// change it.
    pub async fn account_for_token(&self, token: &Token) -> Option<Account> {
        self.inner
            .lock()
            .await
            .sessions
            .get(token)
            .map(|session| session.account.clone())
    }
}

#[cfg(test)]
mod test_support;
#[cfg(test)]
mod tests;
