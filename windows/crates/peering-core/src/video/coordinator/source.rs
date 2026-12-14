//! Which display the coordinator captures: starting the default, switching on a client's request, and stopping when nobody
//! is attached.

use peering_wire::quality::even_size;
use peering_wire::source::CaptureSource;

use super::{CoordinatorError, Recovery, VideoCoordinator};
use crate::ports::capture::{Capture, CaptureError};
use crate::ports::encoder::Encoder;

impl<C: Capture, E: Encoder> VideoCoordinator<C, E> {
    /// Starts capture when nothing is running: the source a client chose, else the primary display, else the first.
    /// The default is not recorded as a choice, so it is dropped again when the last client leaves.
    pub fn ensure_capturing(&mut self, now: f64) -> Result<(), CoordinatorError> {
        if self.source.is_some() {
            return Ok(());
        }
        let target = match self.chosen_source.clone() {
            Some(source) => source,
            None => {
                let displays = self.capture.list_displays();
                let display = displays
                    .iter()
                    .find(|display| display.is_primary)
                    .or_else(|| displays.first())
                    .ok_or_else(|| CaptureError::Failed("no display is attached".to_owned()))?;
                CaptureSource::Display { id: display.id }
            }
        };
        let chosen = self.chosen_source.clone();
        self.set_source(target, now)?;
        self.chosen_source = chosen;
        Ok(())
    }

    /// Once nobody is attached the capture is stopped and the client's choice forgotten, so the next client starts
    /// from the default display rather than from whatever the last one left running.
    pub fn stop_when_idle(&mut self) {
        if !self.clients.is_empty() {
            return;
        }
        self.forget_chosen_source_if_idle();
        self.capture.stop();
        self.source = None;
        self.last_raw = None;
        self.last_config = None;
        self.capture_started_at = None;
        self.frame_ever_seen = false;
        self.no_frames = false;
        self.recovery = Recovery::default();
    }

    /// Switches capture to a display or window. A switch to the source already running changes nothing. A start that fails
    /// after taking the running capture down puts the previous source back, else the primary display, so the phone keeps a
    /// picture; the failure is still returned so the phone is told.
    pub fn set_source(&mut self, source: CaptureSource, now: f64) -> Result<(), CoordinatorError> {
        let previous = self.source.clone();
        let chosen_before = self.chosen_source.clone();
        let failure = match self.begin_source(source.clone(), now) {
            Ok(()) => return Ok(()),
            Err(error) => error,
        };
        if self.source.is_none() && !matches!(failure, CoordinatorError::UnsupportedSource(_)) {
            let earlier = previous.filter(|earlier| *earlier != source);
            let replacement = earlier.clone().or_else(|| self.default_source().filter(|main| *main != source));
            if let Some(replacement) = replacement {
                // The error to report is the switch's own; a replacement that fails too leaves the capture to the recovery.
                let restored = self.begin_source(replacement, now).is_ok();
                // The default is what a client with no choice gets, so putting it back records no choice.
                if earlier.is_none() || !restored {
                    self.chosen_source = chosen_before;
                }
            }
        }
        Err(failure)
    }

    /// The display a client with no choice gets: the primary one, else the first.
    fn default_source(&self) -> Option<CaptureSource> {
        let displays = self.capture.list_displays();
        displays.iter().find(|display| display.is_primary).or_else(|| displays.first()).map(|display| CaptureSource::Display { id: display.id })
    }

    fn begin_source(&mut self, source: CaptureSource, now: f64) -> Result<(), CoordinatorError> {
        if !matches!(source, CaptureSource::Display { .. } | CaptureSource::Window { .. }) {
            return Err(CoordinatorError::UnsupportedSource(source.stable_id()));
        }
        if self.source.as_ref() == Some(&source) {
            self.chosen_source = Some(source);
            return Ok(());
        }
        let (width, height) = self.start_capture(&source, true)?;
        self.size = even_size(width, height);
        let (width, height) = self.size;
        self.encoder.configure(width, height, self.pacer.rate(), self.target_bitrate_bps())?;
        self.source = Some(source.clone());
        self.last_raw = None;
        self.chosen_source = Some(source);
        self.last_config = None;
        self.config_pending = false;
        self.keyframe_pending = true;
        self.reconfigure_pending = false;
        self.pacer.restart();
        self.capture_started_at = Some(now);
        self.recovery = Recovery::default();
        self.recovery.restarted(now);
        self.frame_ever_seen = false;
        self.no_frames = false;
        Ok(())
    }

    /// Starts the capture on a display or a window and returns its size in pixels. With `replacing`, the running source is
    /// forgotten once the new one is known to exist, so one that then fails to start leaves none running.
    pub(super) fn start_capture(&mut self, source: &CaptureSource, replacing: bool) -> Result<(u32, u32), CoordinatorError> {
        match source {
            CaptureSource::Display { id } => {
                let display = self
                    .capture
                    .list_displays()
                    .into_iter()
                    .find(|display| display.id == *id)
                    .ok_or(CaptureError::DisplayNotFound(*id))?;
                if replacing {
                    self.source = None;
                    self.last_raw = None;
                }
                self.capture.start(*id)?;
                Ok((display.pixel_width, display.pixel_height))
            }
            CaptureSource::Window { id } => {
                let window = self
                    .capture
                    .list_windows()
                    .into_iter()
                    .find(|window| window.id == *id)
                    .ok_or(CaptureError::WindowNotFound(*id))?;
                if replacing {
                    self.source = None;
                    self.last_raw = None;
                }
                self.capture.start_window(*id)?;
                Ok((window.pixel_width, window.pixel_height))
            }
            other => Err(CoordinatorError::UnsupportedSource(other.stable_id())),
        }
    }
}
