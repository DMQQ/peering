//! The video routing table: which session each token belongs to and where each end was heard.
//! [`Table`] is pure (no lock, no clock); [`VideoRoutes`] is the lock the datagram path shares.

use std::collections::HashMap;
use std::net::SocketAddr;
use std::sync::{Mutex as StdMutex, MutexGuard, PoisonError};
use std::time::{Duration, Instant};

use super::{Token, CLIENT_SLOT};

/// Names one session inside the routing table, so a session's two routes can be talked about as one
/// thing without naming a token. Minted here rather than taken from a token, because a token is an
/// addressing hint that has no business being copied into a log line.
pub type SessionId = u64;

/// How long a slot must have been silent before a datagram from another IP may take it. Longer
/// than the clients' 10 second keepalive, so a live end cannot be moved by someone who saw its token.
const FOREIGN_REBIND_AFTER: Duration = Duration::from_secs(25);

/// A slot follows its end to a new port freely (a NAT remapping), but to a new IP only once the old
/// address has gone quiet: a spoofed or observed token must not redirect a live stream elsewhere.
fn may_bind(route: &Route, from: SocketAddr, now: Instant) -> bool {
    let Some(bound) = route.addr else { return true };
    if fold(bound).ip() == fold(from).ip() {
        return true;
    }
    route
        .last_active
        .is_none_or(|last| now.saturating_duration_since(last) >= FOREIGN_REBIND_AFTER)
}

/// One end's place in the routing table: which session a token belongs to, which end is its peer,
/// and where that end has been heard from.
///
/// There is no slot number here, and that is deliberate rather than an omission. A route knows its
/// peer's token, and a session has exactly two slots, so "the other slot's address" is the peer's
/// address and a number would only restate which of the two this is. Carrying the peer's token
/// instead is what keeps this one table: the alternative keys routes by session and slot and needs
/// a second table to get from a token to them, and two tables can be made to disagree.
#[derive(Debug, Clone, Copy)]
pub(super) struct Route {
    /// Both of a session's routes carry the same id, which is what lets a sweep of the table take a
    /// session's two ends away together.
    pub(super) session: SessionId,
    /// The other end's token, so its address is one more lookup in this table rather than a second
    /// table that would have to be kept in step with this one.
    pub(super) peer: Token,
    /// Where this end is, once a datagram has arrived from it.
    ///
    /// **The datagram's source address is the binding.** There is no separate handshake that
    /// records it and no state that survives an end moving: a datagram from a new address moves the
    /// slot to that address, which is what lets a carrier NAT change a mapping mid-session and the
    /// video resume without either end having to notice it happened.
    pub(super) addr: Option<SocketAddr>,
    /// When a datagram last arrived from this end. A session's own clock is the later of its two,
    /// because a session has not gone quiet while either end is still talking, see
    /// [`Table::has_gone_quiet`].
    pub(super) last_active: Option<Instant>,
    /// Datagrams with a payload that were forwarded from this end, and their payload bytes. Bare
    /// tokens and datagrams with nowhere to go are not counted: this answers "did a picture cross".
    pub(super) datagrams: u64,
    pub(super) bytes: u64,
    /// When this end's first forwarded payload arrived, for the time-to-first-picture a session
    /// line reports.
    pub(super) first_forwarded: Option<Instant>,
    /// When any datagram first arrived from this end.
    pub(super) first_heard: Option<Instant>,
}

/// When a session's two ends have been heard over UDP, for liveness and for metering a session
/// that has no control splice.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq)]
pub struct Heard {
    /// The latest datagram from either end.
    pub last: Option<Instant>,
    /// The moment both ends had been heard, which is when a UDP-only session's meter starts.
    pub both_since: Option<Instant>,
}

/// What crossed the video socket for one session, read when the session ends. A relayed session
/// whose `from_host_datagrams` is zero had its picture carried some other way (the control
/// channel) or not at all.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq)]
pub struct VideoUsage {
    pub from_client_datagrams: u64,
    pub from_client_bytes: u64,
    pub from_host_datagrams: u64,
    pub from_host_bytes: u64,
    /// Whether each end ever claimed its slot with any datagram. A session whose host never did is
    /// the plainest sign that UDP is not getting through to the relay from that end.
    pub client_bound: bool,
    pub host_bound: bool,
    /// When the host's first forwarded payload arrived: the first picture frame over UDP.
    pub first_from_host: Option<Instant>,
}

/// What the routing table made of one datagram's token.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Routed {
    /// The sender's address is bound to this token's slot, and the other end is at this address.
    /// Whatever followed the token goes there.
    Peer(SocketAddr),
    /// The sender is bound and the other end has not claimed its slot, so there is nowhere to send
    /// it. Not an error and not worth counting: it is the ordinary state of a session whose second
    /// end has not started yet.
    NoPeer,
    /// Nothing was bound and nothing is sent: either no session holds this token, or the address it
    /// arrived from already holds the other slot of the session it claims.
    Dropped,
}

/// The relay's video routing table: every live session's tokens, and where each of its ends is.
///
/// **One table, because there is one socket.** The token in a datagram's first sixteen bytes is the
/// whole of the demultiplexer, `udp_relay` carries the wire shape and the argument for it, so this
/// answers "whose datagram is this, and where does it go" in one lookup, for every session at once.
///
/// **Each end still holds a different token, and that is still the whole design.** One shared token
/// cannot express what a binding has to say: both ends would send the same prefix, so the relay
/// could not attribute a re-bind to a slot, and a phone whose carrier moved its NAT mapping
/// mid-session would be indistinguishable from a stranger taking the Mac's place. It would also make
/// a slot depend on which packet happened to arrive first, so "slot 0" in a log would mean the phone
/// or the Mac depending on timing. Two tokens make the mapping fixed, slot 0 is always the client,
/// slot 1 is always the host, whoever speaks first, and make "this address is already the other
/// end" a question with an answer.
///
/// A `std::sync::Mutex` guards this rather than a tokio one, for the same reason it did when it
/// guarded one session's pairing: it is taken on the datagram path and nothing here awaits, so a
/// tokio mutex would add a queue for no reason. What it now holds across is a lookup, a store and
/// the address to send to, never the send itself, which happens after the guard is released.
pub struct VideoRoutes {
    pub(super) inner: StdMutex<Table>,
}

#[derive(Default)]
pub(super) struct Table {
    pub(super) routes: HashMap<Token, Route>,
    /// Hands out [`SessionId`]s. Never reused, so an id means one session for the life of the
    /// process and a stale id in a log line can be told from a live one.
    minted: SessionId,
}

impl Default for VideoRoutes {
    fn default() -> Self {
        Self::new()
    }
}

/// A lock around the pure [`Table`]: every method takes the guard, delegates, and lets go, so no
/// send or charge ever happens under it.
impl VideoRoutes {
    pub fn new() -> Self {
        Self { inner: StdMutex::new(Table::default()) }
    }

    pub fn open(&self, tokens: &[Token; 2]) {
        lock(&self.inner).open(tokens);
    }

    pub fn close(&self, tokens: &[Token; 2]) -> VideoUsage {
        lock(&self.inner).close(tokens)
    }

    #[cfg(test)]
    pub fn route(&self, token: &Token, from: SocketAddr) -> Routed {
        self.route_sized(token, from, 0)
    }

    /// Routes one datagram's token carrying `payload_len` bytes after it. See [`Table::route_at`].
    pub fn route_sized(&self, token: &Token, from: SocketAddr, payload_len: usize) -> Routed {
        self.route_at(token, from, payload_len, Instant::now())
    }

    pub(crate) fn route_at(&self, token: &Token, from: SocketAddr, payload_len: usize, now: Instant) -> Routed {
        lock(&self.inner).route_at(token, from, payload_len, now)
    }

    /// Whether a live session holds `token`, without binding anything.
    pub fn knows(&self, token: &Token) -> bool {
        lock(&self.inner).routes.contains_key(token)
    }

    /// See [`Table::reap_at`].
    pub fn reap(&self, idle_ttl: Duration) -> usize {
        lock(&self.inner).reap_at(Instant::now(), idle_ttl)
    }

    pub fn heard(&self, tokens: &[Token; 2]) -> Heard {
        lock(&self.inner).heard(tokens)
    }

    /// The number of live sessions. Two routes each, so half the table.
    pub fn len(&self) -> usize {
        lock(&self.inner).routes.len() / 2
    }

    pub fn is_empty(&self) -> bool {
        self.len() == 0
    }
}

impl Table {
    /// Whether a session has been silent from **both** ends for longer than `idle_ttl`.
    ///
    /// Both, because the clock that decides is the later of the two ends': a session whose Mac is
    /// still sending frames is alive whatever its phone last said. A session that has never carried
    /// a datagram has no clock and is not idle, nothing has started yet.
    fn has_gone_quiet(&self, route: &Route, now: Instant, idle_ttl: Duration) -> bool {
        let peer = self
            .routes
            .get(&route.peer)
            .and_then(|peer| peer.last_active);

        let last = match (route.last_active, peer) {
            (Some(mine), Some(theirs)) => Some(mine.max(theirs)),
            (mine, theirs) => mine.or(theirs),
        };
        last.is_some_and(|at| now.saturating_duration_since(at) >= idle_ttl)
    }

    /// Registers both ends of a new session.
    ///
    /// Nothing else puts a token in the table, so an unknown token stays unknown: there is no path
    /// by which traffic can create a route, and therefore none by which a stranger can invent a
    /// session to be forwarded into.
    pub(super) fn open(&mut self, tokens: &[Token; 2]) {
        let session = self.minted;
        self.minted += 1;

        // Both halves under one lock, so no datagram can find half a session in the table.
        for (slot, token) in tokens.iter().enumerate() {
            self.routes.insert(
                *token,
                Route {
                    session,
                    peer: tokens[1 - slot],
                    addr: None,
                    last_active: None,
                    datagrams: 0,
                    bytes: 0,
                    first_forwarded: None,
                    first_heard: None,
                },
            );
        }
    }

    /// Retires both ends of a session. Called wherever a session ends: released when its control
    /// splice finishes, superseded by a reconnect, or swept for having gone quiet.
    ///
    /// **The pair goes together.** A route left behind is a token that still forwards, towards an
    /// address that will never answer again, and it would now be left behind in a table that
    /// outlives every session instead of in a socket that died with one. That is why teardown is a
    /// call here rather than a dropped handle somewhere, and why every path that removes a session
    /// from the registry calls it.
    pub(super) fn close(&mut self, tokens: &[Token; 2]) -> VideoUsage {
        let mut usage = VideoUsage::default();
        for (slot, token) in tokens.iter().enumerate() {
            let Some(route) = self.routes.remove(token) else { continue };
            if slot == CLIENT_SLOT {
                usage.from_client_datagrams = route.datagrams;
                usage.from_client_bytes = route.bytes;
                usage.client_bound = route.addr.is_some();
            } else {
                usage.from_host_datagrams = route.datagrams;
                usage.from_host_bytes = route.bytes;
                usage.host_bound = route.addr.is_some();
                usage.first_from_host = route.first_forwarded;
            }
        }
        usage
    }

    pub(super) fn route_at(&mut self, token: &Token, from: SocketAddr, payload_len: usize, now: Instant) -> Routed {
        let Some(route) = self.routes.get(token).copied() else {
            return Routed::Dropped;
        };

        // Read before anything is written, and the read is the check. An address that already holds
        // the *other* slot of this session cannot claim this one: the send that would follow is a
        // send back to the address that just sent, so the relay would be reflecting an end's own
        // bytes at it, and a stream that feeds itself never drains. Refusing is also the answer for
        // two ends that arrive from one address for any other reason, one NAT in front of both, a
        // client that bound the peer's port, where every forward would be that same reflection.
        let peer = self.routes.get(&route.peer).and_then(|peer| peer.addr);
        if peer == Some(from) {
            return Routed::Dropped;
        }
        if !may_bind(&route, from, now) {
            return Routed::Dropped;
        }

        // The entry was read under this same guard and nothing above this line awaits, so it is
        // still there and `get_mut` cannot be `None`. The branch is here rather than an `expect`
        // because the two ways of being wrong are not equal: a router that panicked would take
        // every session's video with it, and this one would at worst drop a binding that the
        // sender's next datagram makes again.
        let forwarded = peer.is_some() && payload_len > 0;
        if let Some(route) = self.routes.get_mut(token) {
            route.addr = Some(from);
            route.last_active = Some(now);
            route.first_heard.get_or_insert(now);
            if forwarded {
                route.datagrams += 1;
                route.bytes += payload_len as u64;
                route.first_forwarded.get_or_insert(now);
            }
        }

        match peer {
            Some(peer) => Routed::Peer(peer),
            None => Routed::NoPeer,
        }
    }

    /// Drops sessions that have heard nothing from either end for `idle_ttl`, returning how many
    /// went.
    ///
    /// A session that has never carried a datagram has no clock at all and is left alone: it is
    /// unstarted rather than idle, and what ends it is the registry's own sweep. `Duration::ZERO`
    /// therefore takes every session that has ever spoken and no session that has not, which is
    /// what a test wants to say without waiting, and is close to what an operator is asking when
    /// they ask whether this table holds only sessions that are still alive.
    pub(super) fn reap_at(&mut self, now: Instant, idle_ttl: Duration) -> usize {

        // Collected before anything is removed, so no decision is taken about a table a previous
        // removal has already changed. Grouped by session, because the pair is what goes: an end
        // whose other end is still talking has not gone quiet, and half a session left behind is
        // the state this file exists to avoid.
        let mut expired: HashMap<SessionId, [Token; 2]> = HashMap::new();
        for (token, route) in self.routes.iter() {
            if self.has_gone_quiet(route, now, idle_ttl) {
                expired.entry(route.session).or_insert([*token, route.peer]);
            }
        }

        for pair in expired.values() {
            self.routes.remove(&pair[0]);
            self.routes.remove(&pair[1]);
        }
        expired.len()
    }

    /// When a session's ends were heard. Default when its routes are gone.
    pub(super) fn heard(&self, tokens: &[Token; 2]) -> Heard {
        let [client, host] = tokens.map(|token| self.routes.get(&token));
        let ends = [client, host];
        let last = ends.iter().flatten().filter_map(|route| route.last_active).max();
        let both_since = match (client.and_then(|r| r.first_heard), host.and_then(|r| r.first_heard)) {
            (Some(a), Some(b)) => Some(a.max(b)),
            _ => None,
        };
        Heard { last, both_since }
    }
}

/// A peer's address as the family it actually is, with the v4-mapping folded away.
///
/// `SocketAddr::is_ipv4` answers `false` for a v4-mapped address, because it is an `Ipv6Addr` with
/// an IPv4 address inside it, which is exactly the trap this whole bug was made of. Everything
/// here works on the folded form so that "is this end on IPv4" means what it says.
pub(super) fn fold(address: SocketAddr) -> SocketAddr {
    match address {
        SocketAddr::V4(_) => address,
        SocketAddr::V6(v6) => match v6.ip().to_ipv4_mapped() {
            Some(v4) => SocketAddr::new(std::net::IpAddr::V4(v4), v6.port()),
            None => address,
        },
    }
}

/// A poisoned lock only means some other task panicked while holding it, and the data here, tokens
/// and addresses, cannot be left inconsistent by a panic: every mutation is one insert, one remove
/// or a field assignment. Recovering beats propagating, which would now take the video of every
/// session down at once over one session's bookkeeping.
pub(super) fn lock(inner: &StdMutex<Table>) -> MutexGuard<'_, Table> {
    inner.lock().unwrap_or_else(PoisonError::into_inner)
}

#[cfg(test)]
mod tests;
