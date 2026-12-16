//! The capture catalogue the host pushes to each session, built from the displays the capture port reports.

use std::collections::HashMap;

use peering_wire::source::CaptureCatalog;

use crate::ports::capture::{DisplayInfo, WindowInfo};

mod build;
mod session;
#[cfg(test)]
mod tests;

pub use build::display_title;
pub use session::SessionCatalogue;

/// Builds the catalogue from the displays and reports only the catalogues that differ from the last one.
#[derive(Debug, Default)]
pub struct CatalogueService {
    current: Option<CaptureCatalog>,
    /// The thumbnail each source id was last photographed with, attached to its descriptor whenever the catalogue is built.
    pictures: HashMap<String, serde_json::Value>,
    /// The programs pinned to the taskbar, in order, named as the phone's dock names them.
    pinned: Vec<String>,
}

impl CatalogueService {
    pub fn new() -> Self {
        Self::default()
    }

    /// Keeps `picture` for the source `id`. Returns whether it differs from the one held, which means the catalogue changed.
    pub fn set_picture(&mut self, id: &str, picture: serde_json::Value) -> bool {
        if self.pictures.get(id) == Some(&picture) {
            return false;
        }
        self.pictures.insert(id.to_owned(), picture);
        true
    }

    /// Forgets the pictures of sources that are gone, so a closed window's picture is not held for the life of the host.
    pub fn keep_pictures_of(&mut self, live: &std::collections::HashSet<String>) {
        self.pictures.retain(|id, _| live.contains(id));
    }

    /// The taskbar's programs for the next `update`. An empty list leaves `dockBundleIdentifiers` out.
    pub fn set_pinned_programs(&mut self, programs: Vec<String>) {
        self.pinned = programs;
    }

    fn attach_pictures(&self, catalog: &mut CaptureCatalog) {
        for descriptor in catalog.displays.iter_mut().chain(catalog.windows.iter_mut()) {
            descriptor.thumbnail = self.pictures.get(&descriptor.id).cloned();
        }
    }

    /// The catalogue built from the most recent displays, or None before the first update.
    pub fn current(&self) -> Option<&CaptureCatalog> {
        self.current.as_ref()
    }

    /// Returns the new catalogue when the set of displays changed since the last call, and None otherwise.
    pub fn update(&mut self, displays: &[DisplayInfo]) -> Option<CaptureCatalog> {
        self.update_with_windows(displays, &[])
    }

    /// As `update`, with the windows that can be captured listed beside the displays.
    pub fn update_with_windows(&mut self, displays: &[DisplayInfo], windows: &[WindowInfo]) -> Option<CaptureCatalog> {
        let mut catalog = build::build_catalog(displays, windows, &self.pinned);
        self.attach_pictures(&mut catalog);
        if self.current.as_ref() == Some(&catalog) {
            return None;
        }
        self.current = Some(catalog.clone());
        Some(catalog)
    }
}
