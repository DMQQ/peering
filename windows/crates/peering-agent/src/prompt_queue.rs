//! Messages typed while a turn runs. The agent takes one prompt at a time, so the rest wait here and go out as each turn
//! ends. Ported from the Mac's `AgentPromptQueue`.

use peering_wire::agent::AgentSessionState;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Submission {
    Send,
    Queued,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Release {
    Send(String),
    Hold,
    /// How many messages were thrown away.
    Dropped(usize),
}

#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct AgentPromptQueue {
    prompts: Vec<String>,
}

impl AgentPromptQueue {
    pub fn prompts(&self) -> &[String] {
        &self.prompts
    }

    /// Behind a turn in flight, or behind messages already waiting: order is the order typed.
    pub fn submit(&mut self, text: &str, state: AgentSessionState) -> Submission {
        let busy = matches!(state, AgentSessionState::Working | AgentSessionState::AwaitingApproval);
        if busy || !self.prompts.is_empty() {
            self.prompts.push(text.to_owned());
            return Submission::Queued;
        }
        Submission::Send
    }

    /// Removes the message the sender saw at `index`. The queue may have moved since, so a different message there means
    /// the same text is looked for instead.
    pub fn remove(&mut self, text: &str, index: i64) -> bool {
        let seen = usize::try_from(index).ok().filter(|seen| self.prompts.get(*seen).is_some_and(|prompt| prompt == text));
        let Some(found) = seen.or_else(|| self.prompts.iter().position(|prompt| prompt == text)) else {
            return false;
        };
        self.prompts.remove(found);
        true
    }

    /// A chat that failed or ended will never answer, so what waited for it is not sent into the next one.
    pub fn release(&mut self, state: AgentSessionState) -> Release {
        if self.prompts.is_empty() {
            return Release::Hold;
        }
        match state {
            AgentSessionState::Idle => Release::Send(self.prompts.remove(0)),
            AgentSessionState::Failed | AgentSessionState::Exited => Release::Dropped(std::mem::take(&mut self.prompts).len()),
            AgentSessionState::Working | AgentSessionState::AwaitingApproval => Release::Hold,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use AgentSessionState::{AwaitingApproval, Exited, Failed, Idle, Working};

    fn holding(prompts: &[&str]) -> AgentPromptQueue {
        let mut queue = AgentPromptQueue::default();
        for prompt in prompts {
            queue.submit(prompt, Working);
        }
        queue
    }

    #[test]
    fn an_idle_chat_sends_at_once() {
        let mut queue = AgentPromptQueue::default();
        assert_eq!(queue.submit("a", Idle), Submission::Send);
        assert!(queue.prompts().is_empty());
    }

    #[test]
    fn a_running_turn_queues_including_while_it_waits_on_an_approval() {
        let mut queue = AgentPromptQueue::default();
        assert_eq!(queue.submit("a", Working), Submission::Queued);
        assert_eq!(queue.submit("b", AwaitingApproval), Submission::Queued);
        assert_eq!(queue.prompts(), ["a", "b"]);
    }

    #[test]
    fn waiting_messages_keep_the_order_even_once_the_chat_is_idle() {
        let mut queue = holding(&["a"]);
        assert_eq!(queue.submit("b", Idle), Submission::Queued);
        assert_eq!(queue.prompts(), ["a", "b"]);
    }

    #[test]
    fn a_turn_end_releases_one_at_a_time() {
        let mut queue = holding(&["a", "b"]);
        assert_eq!(queue.release(Working), Release::Hold);
        assert_eq!(queue.release(Idle), Release::Send("a".to_owned()));
        assert_eq!(queue.prompts(), ["b"]);
        assert_eq!(queue.release(Idle), Release::Send("b".to_owned()));
        assert_eq!(queue.release(Idle), Release::Hold);
    }

    #[test]
    fn a_chat_that_died_drops_what_waited_for_it() {
        for ended in [Failed, Exited] {
            let mut queue = holding(&["a", "b"]);
            assert_eq!(queue.release(ended), Release::Dropped(2));
            assert!(queue.prompts().is_empty());
        }
    }

    #[test]
    fn the_message_at_the_index_goes_when_it_is_still_there() {
        let mut queue = holding(&["a", "b", "a"]);
        assert!(queue.remove("a", 2));
        assert_eq!(queue.prompts(), ["a", "b"]);
    }

    #[test]
    fn a_shifted_queue_loses_the_same_text_and_not_the_neighbour() {
        let mut queue = holding(&["b", "c"]);
        assert!(queue.remove("b", 1));
        assert_eq!(queue.prompts(), ["c"]);
    }

    #[test]
    fn a_message_already_sent_removes_nothing_at_any_index() {
        for index in [0, 5, -1] {
            let mut queue = holding(&["c"]);
            assert!(!queue.remove("a", index));
            assert_eq!(queue.prompts(), ["c"]);
        }
    }
}
