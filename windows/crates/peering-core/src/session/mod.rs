//! Host session logic: handshake, liveness and command dispatch.

pub mod actions;
pub mod deps;
pub mod dispatch;
mod frames;
pub mod handshake;
pub mod held_input;
pub mod liveness;
pub mod single_device;
pub mod slots;
pub mod state;

#[cfg(any(test, feature = "testing"))]
pub mod test_support;

#[cfg(test)]
mod refusal_tests;
