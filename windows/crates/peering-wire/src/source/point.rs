use serde::{Deserialize, Serialize};

/// A point in the captured source's own space: (0,0) top left, (1,1) bottom right.
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct NormalizedPoint {
    pub x: f64,
    pub y: f64,
}

impl NormalizedPoint {
    pub fn clamped(self) -> Self {
        Self { x: unit_interval(self.x), y: unit_interval(self.y) }
    }
}

/// `clamp` passes NaN through, and a NaN cursor coordinate must not reach the host's cursor maths.
fn unit_interval(value: f64) -> f64 {
    if value.is_nan() {
        0.0
    } else {
        value.clamp(0.0, 1.0)
    }
}
