//! Which site files are versioned media, and so safe to cache for good.
//!
//! The marketing photos and clips live under `media/v<N>/`. A changed picture is a new folder
//! (`v2`), never a replaced file, so a URL there names one set of bytes forever and the browser and
//! the CDN may keep it for a year without asking again.

use std::path::{Component, Path};

/// Whether `file` sits inside a `media/v<N>/` folder, at any depth.
pub(super) fn is_versioned(file: &Path) -> bool {
    let names: Vec<&str> = file
        .components()
        .filter_map(|component| match component {
            Component::Normal(name) => name.to_str(),
            _ => None,
        })
        .collect();
    // The last `media` folder wins, so the site's own `media/v1/...` is found even when the site
    // root sits under another folder of that name. A file needs a name of its own after the
    // version folder, or `media/v1` itself (a folder) would count.
    names
        .iter()
        .rposition(|name| *name == "media")
        .is_some_and(|at| names.len() > at + 2 && is_version_folder(names[at + 1]))
}

fn is_version_folder(name: &str) -> bool {
    name.strip_prefix('v')
        .is_some_and(|digits| !digits.is_empty() && digits.bytes().all(|byte| byte.is_ascii_digit()))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_file_in_a_version_folder_is_versioned() {
        assert!(is_versioned(Path::new("/srv/site/media/v1/clips/control.mp4")));
        assert!(is_versioned(Path::new("/srv/site/media/v12/hero-1280.webp")));
    }

    #[test]
    fn other_site_files_are_not() {
        assert!(!is_versioned(Path::new("/srv/site/assets/app-mac.webp")));
        assert!(!is_versioned(Path::new("/srv/site/index.html")));
        assert!(!is_versioned(Path::new("/srv/site/download/Peering.dmg")));
    }

    #[test]
    fn the_folder_must_be_a_version_number() {
        assert!(!is_versioned(Path::new("/srv/site/media/latest/hero.webp")));
        assert!(!is_versioned(Path::new("/srv/site/media/v/hero.webp")));
        assert!(!is_versioned(Path::new("/srv/site/media/v1a/hero.webp")));
        assert!(!is_versioned(Path::new("/srv/site/media/hero.webp")));
    }

    #[test]
    fn the_version_folder_itself_is_not_a_file() {
        assert!(!is_versioned(Path::new("/srv/site/media/v1")));
    }

    #[test]
    fn the_site_root_may_sit_under_another_media_folder() {
        assert!(is_versioned(Path::new("/home/media/site/media/v1/hero.webp")));
        assert!(!is_versioned(Path::new("/home/media/site/assets/og.jpg")));
    }
}
