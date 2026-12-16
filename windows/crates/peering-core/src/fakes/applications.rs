//! A process table that records what was ended instead of ending it.

use std::sync::Mutex;

use super::lock;
use crate::ports::applications::{ApplicationControl, RunningProcess};

pub struct FakeApplications {
    processes: Vec<RunningProcess>,
    own_process_id: u32,
    unkillable: Vec<u32>,
    ended: Mutex<Vec<u32>>,
}

impl FakeApplications {
    /// `(process id, program)` pairs, and the id the host itself runs as.
    pub fn new(processes: &[(u32, &str)], own_process_id: u32) -> Self {
        Self {
            processes: processes.iter().map(|(id, program)| RunningProcess { id: *id, program: (*program).to_owned() }).collect(),
            own_process_id,
            unkillable: Vec::new(),
            ended: Mutex::new(Vec::new()),
        }
    }

    /// The ids `terminate` refuses, as a process that is protected or already gone does.
    pub fn refusing(mut self, ids: &[u32]) -> Self {
        self.unkillable = ids.to_vec();
        self
    }

    pub fn ended(&self) -> Vec<u32> {
        lock(&self.ended).clone()
    }
}

impl ApplicationControl for FakeApplications {
    fn can_end_programs(&self) -> bool {
        true
    }

    fn processes(&self) -> Vec<RunningProcess> {
        self.processes.clone()
    }

    fn terminate(&self, process_id: u32) -> bool {
        if self.unkillable.contains(&process_id) {
            return false;
        }
        lock(&self.ended).push(process_id);
        true
    }

    fn own_process_id(&self) -> u32 {
        self.own_process_id
    }
}
