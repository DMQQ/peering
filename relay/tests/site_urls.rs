//! The site as a crawler meets it: one URL per page, and an honest answer for every page removed.
//!
//! Served from the repository's own `site` folder over a real socket, so a page deleted without
//! a redirect, or a redirect left pointing at a deleted page, fails here.

use std::path::{Path, PathBuf};
use std::sync::Arc;

use peeringd::limits::PeerLimiter;
use peeringd::supervise::Health;
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::{TcpListener, TcpStream};

async fn serve_the_site() -> std::net::SocketAddr {
    let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
    let address = listener.local_addr().unwrap();
    let root: PathBuf = Path::new(env!("CARGO_MANIFEST_DIR")).join("site");
    tokio::spawn(peeringd::web::serve(
        Arc::new(listener),
        Arc::new(root),
        Arc::new(Health::default()),
        Arc::new(PeerLimiter::default()),
    ));
    address
}

/// The status and the `Location` header of a GET for `path`.
async fn get(address: std::net::SocketAddr, path: &str) -> (u16, Option<String>) {
    let mut stream = TcpStream::connect(address).await.unwrap();
    let request = format!("GET {path} HTTP/1.1\r\nHost: getpeering.app\r\nConnection: close\r\n\r\n");
    stream.write_all(request.as_bytes()).await.unwrap();
    let mut response = Vec::new();
    stream.read_to_end(&mut response).await.unwrap();
    let head = String::from_utf8_lossy(&response);
    let head = head.split("\r\n\r\n").next().unwrap_or_default();
    let status = head.split(' ').nth(1).and_then(|code| code.parse().ok()).unwrap_or(0);
    let location = head.lines().find_map(|line| line.strip_prefix("Location: ")).map(str::to_string);
    (status, location)
}

#[tokio::test]
async fn kept_pages_answer_at_one_url() {
    let site = serve_the_site().await;
    for path in [
        "/", "/download", "/support", "/privacy", "/terms", "/mac", "/ai-setup",
        "/how-to-pair-iphone-mac", "/keep-mac-awake-for-remote-access", "/mac-mini-remote-access",
        "/coding-agent-notifications", "/control-mac-from-android", "/remote-desktop-apps-compared",
        "/blog", "/blog/what-the-relay-can-see", "/de", "/ja/download", "/zh/how-to-pair-iphone-mac",
        "/sitemap.xml", "/robots.txt", "/llms.txt", "/ai-setup.txt", "/updates/appcast.xml",
    ] {
        assert_eq!(get(site, path).await, (200, None), "{path}");
    }
    for (duplicate, page) in [
        ("/index.html", "/"),
        ("/download.html", "/download"),
        ("/download/", "/download"),
        ("/de/", "/de"),
        ("/de/index.html", "/de"),
        ("/blog/", "/blog"),
        ("/blog/index.html", "/blog"),
        ("/mac/?id=ABC", "/mac?id=ABC"),
    ] {
        assert_eq!(get(site, duplicate).await, (301, Some(page.to_string())), "{duplicate}");
    }
}

#[tokio::test]
async fn a_merged_page_redirects_to_a_page_that_is_served() {
    let site = serve_the_site().await;
    for (old, successor) in [
        ("/access-your-mac-from-anywhere", "/blog/connect-iphone-to-mac-anywhere"),
        ("/android-phone-as-mac-trackpad", "/control-mac-from-android"),
        ("/android-tablet-remote-desktop", "/control-mac-from-android"),
        ("/apple-remote-desktop-alternative", "/remote-desktop-apps-compared"),
        ("/apple-remote-desktop-vs-screen-sharing", "/remote-desktop-apps-compared"),
        ("/best-remote-desktop-app-for-ipad", "/remote-desktop-apps-compared"),
        ("/chrome-remote-desktop-alternative", "/remote-desktop-apps-compared"),
        ("/claude-code-mobile-apps-compared", "/coding-agent-notifications"),
        ("/claude-code-on-android", "/coding-agent-notifications"),
        ("/claude-code-on-iphone", "/coding-agent-notifications"),
        ("/codex-on-your-phone", "/coding-agent-notifications"),
        ("/control-windows-pc-from-phone", "/download"),
        ("/mac-remote-android-vs-iphone", "/control-mac-from-android"),
        ("/remote-desktop-for-mac", "/"),
        ("/rustdesk-alternative-for-mac", "/remote-desktop-apps-compared"),
        ("/screens-alternative", "/remote-desktop-apps-compared"),
        ("/screens-vs-jump-desktop", "/remote-desktop-apps-compared"),
        ("/teamviewer-alternative-for-mac", "/remote-desktop-apps-compared"),
        ("/fr/remote-desktop-for-mac", "/fr"),
        ("/ko/control-windows-pc-from-phone", "/ko/download"),
    ] {
        assert_eq!(get(site, old).await, (301, Some(successor.to_string())), "{old}");
        assert_eq!(get(site, successor).await, (200, None), "{successor}, the successor of {old}");
    }
}

#[tokio::test]
async fn a_removed_translation_is_gone_and_an_unknown_path_is_not_found() {
    let site = serve_the_site().await;
    for path in [
        "/de/blog", "/es/blog/mac-screen-streaming", "/fr/screens-alternative", "/it/claude-code-on-android",
        "/ja/coding-agent-notifications", "/ko/control-mac-from-android", "/pt/remote-desktop-apps-compared",
        "/ru/access-your-mac-from-anywhere", "/zh/teamviewer-alternative-for-mac", "/de/best-remote-desktop-app-for-ipad.html",
    ] {
        assert_eq!(get(site, path).await, (410, None), "{path}");
    }
    for path in ["/no-such-page", "/de/no-such-page", "/404", "/404.html"] {
        assert_eq!(get(site, path).await, (404, None), "{path}");
    }
}
