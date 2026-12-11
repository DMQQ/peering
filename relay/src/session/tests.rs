
use super::test_support::*;
use super::*;

use crate::config::PlanAllowances;
use crate::quota::{Plan, QuotaTracker};

/// **The ceiling, and the attack it is for.** Nothing authenticates a session request: anyone
/// who can open a signalling connection can invent a client id and ask for a session, so
/// without this a loop that varies the id creates a session per message until the box runs out
/// of memory, and every session it creates outlives the socket that asked for it.
#[tokio::test]
async fn the_registry_refuses_past_its_ceiling() {
    let registry = Registry::new(2);
    let (_quota, account) = client_account();

    assert!(registry.allocate("mac", "phone-one", account.clone()).await.is_some());
    assert!(registry.allocate("mac", "phone-two", account.clone()).await.is_some());
    assert!(
        registry.allocate("mac", "phone-three", account).await.is_none(),
        "the third session is refused rather than allocated"
    );
    assert_eq!(registry.len().await, 2, "and nothing was inserted");
}

/// **A reconnect at the ceiling is not a new session.** A phone asking for a Mac it already has
/// a session with is replacing that session, not adding one, and refusing it would strand the
/// one client that is doing exactly the right thing while the relay is busy.
#[tokio::test]
async fn a_reconnect_at_the_ceiling_replaces_its_own_session() {
    let registry = Registry::new(1);
    let (_quota, account) = client_account();

    let first = registry.allocate("mac", "phone", account.clone()).await;
    assert!(first.is_some());
    let first_token = first.expect("just checked").control_token;

    let second = registry.allocate("mac", "phone", account.clone()).await;
    assert!(second.is_some(), "the same pair again is a replacement, not a new session");
    assert!(
        registry.video_token_for(&first_token).await.is_none(),
        "and the session it replaced is gone"
    );

    assert!(
        registry.allocate("mac", "someone-else", account).await.is_none(),
        "while a different pair is still refused"
    );
}

#[tokio::test]
async fn allocate_hands_out_distinct_tokens() {
    let registry = Registry::new(usize::MAX);
    let (_quota, account) = client_account();
    let a = registry.allocate("mac", "phone", account.clone()).await.expect("room for a session");
    let b = registry.allocate("mac", "other-phone", account).await.expect("room for a session");

    assert_ne!(a.control_token, b.control_token);
    assert_ne!(a.video_tokens, b.video_tokens);
    // And the two ends of one session do not share theirs either. That is what makes a re-bind
    // unambiguous, and it is why the two `SessionReady` messages differ.
    assert_ne!(a.video_tokens[CLIENT_SLOT], a.video_tokens[HOST_SLOT]);
    assert_eq!(registry.len().await, 2);
}

#[tokio::test]
async fn reallocating_for_the_same_pair_supersedes_the_old_session() {
    let registry = Registry::new(usize::MAX);
    let (_quota, account) = client_account();
    let first = registry.allocate("mac", "phone", account.clone()).await.expect("room for a session");
    let second = registry.allocate("mac", "phone", account).await.expect("room for a session");

    assert_eq!(registry.len().await, 1, "one phone, one Mac, one session");
    assert!(registry.video_token_for(&first.control_token).await.is_none());
    assert!(registry.video_token_for(&second.control_token).await.is_some());

    // And the superseded session's video routes went with it. This is the teardown that has to
    // happen *while the relay is still running*, which is the difference the shared table makes:
    // there is no socket closing behind a superseded session to make forgetting it harmless.
    assert_eq!(
        registry.routes().route(&first.video_tokens[CLIENT_SLOT], addr(1, 5000)),
        Routed::Dropped
    );
    assert_ne!(
        registry.routes().route(&second.video_tokens[CLIENT_SLOT], addr(1, 5000)),
        Routed::Dropped,
        "the replacement's tokens are the ones that route now"
    );
}

#[tokio::test]
async fn a_released_session_leaves_nothing_routable_behind() {
    let registry = Registry::new(usize::MAX);
    let (_quota, account) = client_account();
    let allocated = registry.allocate("mac", "phone", account).await.expect("room for a session");
    let [client, host] = allocated.video_tokens;

    registry.release(&allocated.control_token).await;

    assert_eq!(registry.routes().route(&client, addr(1, 5000)), Routed::Dropped);
    assert_eq!(registry.routes().route(&host, addr(2, 6000)), Routed::Dropped);
    assert!(registry.routes().is_empty());
}

#[tokio::test]
async fn the_sweep_retires_the_video_routes_of_what_it_sweeps() {
    // The path that ends the sessions nobody asked to end: a phone that crashed, a Mac that was
    // unplugged. What it must not leave behind is a token that still forwards.
    let registry = Registry::new(usize::MAX);
    let (_quota, account) = client_account();
    let allocated = registry.allocate("mac", "phone", account).await.expect("room for a session");
    let [client, host] = allocated.video_tokens;
    assert_eq!(registry.routes().len(), 1);

    assert_eq!(registry.sweep(Duration::ZERO).await, 1);

    assert_eq!(registry.routes().route(&client, addr(1, 5000)), Routed::Dropped);
    assert_eq!(registry.routes().route(&host, addr(2, 6000)), Routed::Dropped);
    assert!(registry.routes().is_empty());
}

/// **The regression, at the size it actually happened.** A session whose splice is running is
/// not an abandoned session, however long it has been open: the sweep used to judge it by a
/// clock only `join_control` ever wound, so every relayed session lost its video at the TTL
/// while its control connection kept carrying.
#[tokio::test]
async fn a_running_splice_is_not_swept_however_long_it_has_been_open() {
    let registry = Registry::new(usize::MAX);
    let (_quota, account) = client_account();
    let allocated = registry.allocate("mac", "phone", account).await.expect("room for a session");
    let [client, _host] = allocated.video_tokens;

    // A TTL far shorter than a real one, so that a session which has been running for longer
    // than the TTL can be tested in a test's own lifetime. What matters is the relation, not
    // the number: every sweep below is told the session is older than this.
    let ttl = Duration::from_millis(60);

    // Each round waits past the TTL with nothing happening but the splice's own tick, which is
    // what a session being used looks like from the registry's side.
    for round in 0..3 {
        tokio::time::sleep(Duration::from_millis(20)).await;
        registry.touch(&allocated.control_token).await;
        assert_eq!(registry.sweep(ttl).await, 0, "round {}: a live splice was swept", round);
    }

    // And the routes it was holding are still there, which is the part a user notices: the
    // picture stopping while the control connection carries on is what the sweep cost.
    assert_ne!(registry.routes().route(&client, addr(1, 5000)), Routed::Dropped);
    assert_eq!(registry.routes().len(), 1);

    // The contrast, without which the loop above would pass on a TTL that could never sweep
    // anything: left alone, this same session goes, and takes its routes with it.
    tokio::time::sleep(Duration::from_millis(80)).await;
    assert_eq!(registry.sweep(ttl).await, 1);
    assert!(registry.routes().is_empty());
}

#[tokio::test]
async fn the_first_connection_waits_and_the_second_hands_itself_over() {
    let registry = Registry::new(usize::MAX);
    let (_quota, account) = client_account();
    let allocated = registry.allocate("mac", "phone", account).await.expect("room for a session");
    let token = allocated.control_token;

    // Stand-ins for the two live sockets; the pairing logic only moves them around.
    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let listener_addr = listener.local_addr().unwrap();
    let first_socket = TcpStream::connect(listener_addr).await.unwrap();
    let second_socket = TcpStream::connect(listener_addr).await.unwrap();

    let first = registry.join_control(&token, first_socket).await;
    let second = registry.join_control(&token, second_socket).await;
    assert!(matches!(second, Some(Join::HandedOver)));

    // The side that arrived first keeps its own stream and receives the side that arrived
    // second, so it holds both halves and can splice them. Getting this wrong, moving our own
    // stream into the channel and never getting it back, leaves the waiter with one half and
    // nothing to splice it to, which is exactly what this asserts against.
    let Some(Join::Waiting { mine, peer }) = first else {
        panic!("the first connection should be the one waiting");
    };
    assert!(mine.peer_addr().is_ok(), "the waiter keeps its own stream");
    assert!(peer.await.is_ok(), "the peer's stream should arrive");
}

/// **The token is spent once both ends have used it.** It used to be reusable for the whole
/// life of the session, because the waiting slot empties as soon as a pair is joined and
/// nothing else recorded that it had been: a third presentation became a fresh waiter and a
/// fourth was spliced to it. Whoever learned a token could therefore stand in for a real end
/// and have a second splice charged to that session's account.
#[tokio::test]
async fn a_token_that_has_been_used_by_both_ends_joins_nothing_more() {
    let registry = Registry::new(usize::MAX);
    let (_quota, account) = client_account();
    let allocated = registry.allocate("mac", "phone", account).await.expect("room for a session");
    let token = allocated.control_token;

    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let addr = listener.local_addr().unwrap();
    let first = registry
        .join_control(&token, TcpStream::connect(addr).await.unwrap())
        .await
        .expect("the first presentation is the one that waits");
    assert!(matches!(
        registry
            .join_control(&token, TcpStream::connect(addr).await.unwrap())
            .await,
        Some(Join::HandedOver)
    ));

    assert!(
        registry
            .join_control(&token, TcpStream::connect(addr).await.unwrap())
            .await
            .is_none(),
        "a third presentation is refused rather than becoming a new waiter"
    );

    // And the session is otherwise unharmed: the pair that arrived first still has both halves.
    let Join::Waiting { mine, peer } = first else {
        panic!("the first connection should be the one waiting");
    };
    assert!(mine.peer_addr().is_ok());
    assert!(peer.await.is_ok());
}

#[tokio::test]
async fn a_token_that_was_never_issued_joins_nothing() {
    let registry = Registry::new(usize::MAX);
    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let socket = TcpStream::connect(listener.local_addr().unwrap()).await.unwrap();

    assert!(registry.join_control(&[0xff; 16], socket).await.is_none());
}

#[tokio::test]
async fn releasing_a_session_makes_its_token_useless() {
    let registry = Registry::new(usize::MAX);
    let (_quota, account) = client_account();
    let allocated = registry.allocate("mac", "phone", account).await.expect("room for a session");
    registry.release(&allocated.control_token).await;

    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let socket = TcpStream::connect(listener.local_addr().unwrap()).await.unwrap();
    assert!(registry
        .join_control(&allocated.control_token, socket)
        .await
        .is_none());
}

#[tokio::test]
async fn the_sweep_takes_abandoned_sessions_and_leaves_busy_ones() {
    let registry = Registry::new(usize::MAX);
    let (_quota, account) = client_account();
    registry.allocate("mac", "phone", account).await.expect("room for a session");

    assert_eq!(registry.sweep(Duration::from_secs(300)).await, 0);
    assert_eq!(registry.sweep(Duration::ZERO).await, 1);
    assert!(registry.is_empty().await);
}

/// A free account on an allowance of `free_seconds`, with its tracker to read what was charged.
fn metered(free_seconds: u64) -> (Arc<QuotaTracker>, Account) {
    let allowances = PlanAllowances { free_seconds: Some(free_seconds), relay_seconds: None };
    let tracker = Arc::new(QuotaTracker::new(allowances, Default::default()));
    let account = tracker.account("phone", None, Plan::Free);
    (tracker, account)
}

fn charged(tracker: &QuotaTracker, allowance: u64) -> u64 {
    allowance - tracker.remaining("phone", None, Plan::Free).expect("a free plan is bounded")
}

/// An instant far enough back that a test can place datagrams in the past: a meter never
/// charges beyond the real present.
fn an_hour_ago() -> Instant {
    Instant::now() - Duration::from_secs(3600)
}

#[tokio::test]
async fn a_udp_only_session_with_recent_datagrams_survives_the_sweep() {
    let registry = Registry::new(usize::MAX);
    let (_quota, account) = client_account();
    let allocated = registry.allocate("mac", "phone", account).await.expect("room for a session");
    let [client, host] = allocated.video_tokens;
    let ttl = Duration::from_secs(300);
    let later = Instant::now() + Duration::from_secs(600);

    registry.routes().route_at(&client, addr(1, 4000), 100, later);
    registry.routes().route_at(&host, addr(2, 5000), 100, later + Duration::from_secs(250));

    assert_eq!(registry.sweep_at(later + Duration::from_secs(400), ttl).await, 0);
    assert_eq!(registry.len().await, 1);
    assert_eq!(registry.routes().len(), 1);
}

#[tokio::test]
async fn a_udp_only_session_silent_past_the_ttl_is_swept() {
    let registry = Registry::new(usize::MAX);
    let (_quota, account) = client_account();
    let allocated = registry.allocate("mac", "phone", account).await.expect("room for a session");
    let [client, host] = allocated.video_tokens;
    let ttl = Duration::from_secs(300);
    let later = Instant::now() + Duration::from_secs(600);

    registry.routes().route_at(&client, addr(1, 4000), 100, later);
    registry.routes().route_at(&host, addr(2, 5000), 100, later);

    assert_eq!(registry.sweep_at(later + ttl, ttl).await, 1);
    assert!(registry.is_empty().await);
    assert!(registry.routes().is_empty());
}

#[tokio::test]
async fn a_udp_only_session_is_charged_while_datagrams_flow_and_not_while_silent() {
    let (tracker, account) = metered(1800);
    let registry = Registry::new(usize::MAX);
    let allocated = registry.allocate("mac", "phone", account).await.expect("room for a session");
    let [client, host] = allocated.video_tokens;
    let routes = registry.routes();
    let start = an_hour_ago();

    routes.route_at(&client, addr(1, 4000), 100, start);
    registry.meter_datagrams().await;
    assert_eq!(charged(&tracker, 1800), 0, "one end alone is not a session yet");

    routes.route_at(&host, addr(2, 5000), 100, start + Duration::from_secs(5));
    routes.route_at(&client, addr(1, 4000), 100, start + Duration::from_secs(20));
    registry.meter_datagrams().await;
    assert_eq!(charged(&tracker, 1800), 15, "from both ends present to the last datagram");

    routes.route_at(&host, addr(2, 5000), 100, start + Duration::from_secs(35));
    registry.meter_datagrams().await;
    assert_eq!(charged(&tracker, 1800), 30);

    registry.meter_datagrams().await;
    registry.meter_datagrams().await;
    assert_eq!(charged(&tracker, 1800), 30, "silence costs nothing");

    registry.release(&allocated.control_token).await;
    assert_eq!(charged(&tracker, 1800), 30, "nor does the session ending later");
}

#[tokio::test]
async fn a_udp_only_session_whose_allowance_is_spent_loses_its_routes() {
    let (tracker, account) = metered(60);
    let registry = Registry::new(usize::MAX);
    let allocated = registry.allocate("mac", "phone", account).await.expect("room for a session");
    let [client, host] = allocated.video_tokens;
    let routes = registry.routes();
    let start = an_hour_ago();

    routes.route_at(&client, addr(1, 4000), 100, start);
    routes.route_at(&host, addr(2, 5000), 100, start + Duration::from_secs(30));
    assert_eq!(registry.meter_datagrams().await, 0, "allowance left");

    routes.route_at(&client, addr(1, 4000), 100, start + Duration::from_secs(90));
    assert_eq!(registry.meter_datagrams().await, 1);
    assert_eq!(charged(&tracker, 60), 60);
    assert!(registry.is_empty().await);
    assert_eq!(routes.route(&client, addr(1, 4000)), Routed::Dropped, "nothing forwards any more");
}

#[tokio::test]
async fn a_mac_that_asked_is_told_when_a_udp_session_runs_out() {
    let (_tracker, account) = metered(60);
    let registry = Registry::new(usize::MAX);
    let allocated = registry.allocate("mac", "phone", account).await.expect("room for a session");
    let (notice, mut told) = mpsc::channel(4);
    registry.set_host_notice(&allocated.control_token, notice).await;
    let [client, host] = allocated.video_tokens;
    let routes = registry.routes();
    let start = an_hour_ago();

    routes.route_at(&client, addr(1, 4000), 100, start);
    routes.route_at(&host, addr(2, 5000), 100, start + Duration::from_secs(30));
    routes.route_at(&client, addr(1, 4000), 100, start + Duration::from_secs(90));
    assert_eq!(registry.meter_datagrams().await, 1);
    assert_eq!(told.try_recv().ok(), Some(ServerMessage::SessionEnded { reason: "quota".into() }));
}

#[tokio::test]
async fn a_session_with_a_splice_is_not_charged_for_its_datagrams_as_well() {
    let (tracker, account) = metered(1800);
    let registry = Registry::new(usize::MAX);
    let allocated = registry.allocate("mac", "phone", account).await.expect("room for a session");
    let [client, host] = allocated.video_tokens;
    let routes = registry.routes();
    let start = an_hour_ago();

    routes.route_at(&client, addr(1, 4000), 100, start);
    routes.route_at(&host, addr(2, 5000), 100, start + Duration::from_secs(10));
    registry.meter_datagrams().await;
    assert_eq!(charged(&tracker, 1800), 1, "the run is floored at a second");

    let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
    let tcp = listener.local_addr().unwrap();
    let token = allocated.control_token;
    let first = registry.join_control(&token, TcpStream::connect(tcp).await.unwrap()).await;
    assert!(matches!(first, Some(Join::Waiting { .. })));
    routes.route_at(&host, addr(2, 5000), 100, start + Duration::from_secs(20));
    let second = registry.join_control(&token, TcpStream::connect(tcp).await.unwrap()).await;
    assert!(matches!(second, Some(Join::HandedOver)));
    assert_eq!(charged(&tracker, 1800), 10, "settled at the last datagram when the splice took over");

    routes.route_at(&client, addr(1, 4000), 100, start + Duration::from_secs(60));
    registry.meter_datagrams().await;
    assert_eq!(charged(&tracker, 1800), 10, "the splice's own meter charges from here");
}
