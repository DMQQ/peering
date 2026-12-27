//! Pages the site no longer has, and what their old URLs answer.
//!
//! A page folded into another answers 301 to the page that now covers its subject. A page with no
//! successor answers 410. Nothing here points at the home page for want of a better target: a
//! search engine reads a removed page that redirects somewhere unrelated as a soft 404.

/// An old path and the page that took over its subject.
const MERGED: &[(&str, &str)] = &[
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
];

/// Pages that stay in English and whose translations were removed.
const ENGLISH_ONLY: &[&str] = &[
    "/blog",
    "/blog/connect-iphone-to-mac-anywhere",
    "/blog/mac-screen-streaming",
    "/blog/pairing-without-an-account",
    "/blog/remote-input-latency",
    "/blog/what-the-relay-can-see",
    "/coding-agent-notifications",
    "/control-mac-from-android",
    "/remote-desktop-apps-compared",
];

const LANGUAGES: &[&str] = &["de", "es", "fr", "it", "ja", "ko", "pt", "ru", "zh"];

/// Successors that exist in every language folder, so a merged translation can follow its page.
const TRANSLATED_SUCCESSORS: &[&str] = &["/", "/download"];

#[derive(Debug, PartialEq, Eq)]
pub(super) enum Retired {
    Moved(String),
    Gone,
}

/// What a clean path (no `.html`, no trailing slash) answers if its page was retired.
pub(super) fn lookup(path: &str) -> Option<Retired> {
    if let Some(successor) = successor_of(path) {
        return Some(Retired::Moved(successor.to_string()));
    }

    let (language, page) = split_language(path)?;
    if ENGLISH_ONLY.contains(&page) {
        return Some(Retired::Gone);
    }
    // A translation is never sent to a page in another language: it follows its page only when
    // the successor is translated too.
    let successor = successor_of(page)?;
    if !TRANSLATED_SUCCESSORS.contains(&successor) {
        return Some(Retired::Gone);
    }
    Some(Retired::Moved(if successor == "/" {
        format!("/{language}")
    } else {
        format!("/{language}{successor}")
    }))
}

fn successor_of(path: &str) -> Option<&'static str> {
    MERGED.iter().find(|(old, _)| *old == path).map(|(_, new)| *new)
}

/// `/de/download` as (`de`, `/download`). A language folder's own index is not a page under it.
fn split_language(path: &str) -> Option<(&str, &str)> {
    let rest = path.strip_prefix('/')?;
    let (language, _) = rest.split_once('/')?;
    let page = &rest[language.len()..];
    (LANGUAGES.contains(&language) && page.len() > 1).then_some((language, page))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn moved(to: &str) -> Option<Retired> {
        Some(Retired::Moved(to.to_string()))
    }

    #[test]
    fn a_merged_page_moves_to_the_page_that_covers_it() {
        assert_eq!(lookup("/screens-alternative"), moved("/remote-desktop-apps-compared"));
        assert_eq!(lookup("/claude-code-on-iphone"), moved("/coding-agent-notifications"));
        assert_eq!(lookup("/access-your-mac-from-anywhere"), moved("/blog/connect-iphone-to-mac-anywhere"));
    }

    #[test]
    fn a_merged_translation_follows_its_page_only_into_its_own_language() {
        assert_eq!(lookup("/de/remote-desktop-for-mac"), moved("/de"));
        assert_eq!(lookup("/ja/control-windows-pc-from-phone"), moved("/ja/download"));
        assert_eq!(lookup("/de/screens-alternative"), Some(Retired::Gone));
    }

    #[test]
    fn a_removed_translation_of_a_kept_page_is_gone() {
        assert_eq!(lookup("/fr/blog"), Some(Retired::Gone));
        assert_eq!(lookup("/zh/blog/what-the-relay-can-see"), Some(Retired::Gone));
        assert_eq!(lookup("/ko/coding-agent-notifications"), Some(Retired::Gone));
    }

    #[test]
    fn kept_pages_and_unknown_paths_are_left_to_the_file_server() {
        for path in ["/", "/download", "/blog", "/coding-agent-notifications", "/de", "/de/download",
                     "/de/how-to-pair-iphone-mac", "/mac", "/updates/appcast.xml", "/nope", "/xx/blog"] {
            assert_eq!(lookup(path), None, "{path}");
        }
    }

    fn page_exists(site: &std::path::Path, path: &str) -> bool {
        let name = if path == "/" { "index" } else { &path[1..] };
        site.join(format!("{name}.html")).is_file() || site.join(name).join("index.html").is_file()
    }

    #[test]
    fn the_table_matches_the_site_on_disk() {
        let site = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("site");
        for (old, new) in MERGED {
            assert!(!page_exists(&site, old), "{old} is retired but its file is still in the site");
            assert!(page_exists(&site, new), "{old} moves to {new}, which the site does not have");
        }
        for language in LANGUAGES {
            for page in ENGLISH_ONLY {
                assert!(page_exists(&site, page), "{page} is listed as kept in English but is missing");
                assert!(!page_exists(&site, &format!("/{language}{page}")), "/{language}{page} is retired but still in the site");
            }
            for successor in TRANSLATED_SUCCESSORS {
                let path = if *successor == "/" { format!("/{language}") } else { format!("/{language}{successor}") };
                assert!(page_exists(&site, &path), "{path} is a successor the site does not have");
            }
        }
    }

    #[test]
    fn no_successor_is_itself_retired() {
        for (old, new) in MERGED {
            assert_eq!(lookup(new), None, "{old} moves to {new}, which is retired too");
        }
    }
}
