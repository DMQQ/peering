//! A twelve byte question and its answer, sent beside the QUIC traffic on the same socket, with which a phone finds out
//! whether an address reaches this PC before it asks QUIC to validate a path to it. The first byte leaves QUIC's fixed bit
//! clear, so no QUIC stack reads either. Mirrors `DirectProbe.swift`.

const REQUEST_TAG: [u8; 4] = [0x00, 0x50, 0x51, 0x01];
const REPLY_TAG: [u8; 4] = [0x00, 0x50, 0x51, 0x02];
const LENGTH: usize = 12;

/// The answer to `packet`, or `None` when it is not one of these questions. As long as the question, so a forged sender
/// address gains nothing by it.
pub fn reply(packet: &[u8]) -> Option<[u8; LENGTH]> {
    let mut answer: [u8; LENGTH] = packet.try_into().ok()?;
    if !answer.starts_with(&REQUEST_TAG) {
        return None;
    }
    answer[..REPLY_TAG.len()].copy_from_slice(&REPLY_TAG);
    Some(answer)
}

#[cfg(test)]
mod tests {
    use super::*;

    const QUESTION: [u8; 12] = [0x00, 0x50, 0x51, 0x01, 1, 2, 3, 4, 5, 6, 7, 8];

    #[test]
    fn a_question_is_answered_with_the_same_tail_and_a_different_tag() {
        assert_eq!(reply(&QUESTION), Some([0x00, 0x50, 0x51, 0x02, 1, 2, 3, 4, 5, 6, 7, 8]));
    }

    #[test]
    fn an_answer_is_not_answered_and_neither_is_anything_that_is_not_a_question() {
        let answer = reply(&QUESTION).expect("a question");
        assert_eq!(reply(&answer), None, "two hosts would echo each other for ever");
        assert_eq!(reply(&[0]), None);
        assert_eq!(reply(&[0xC0; 12]), None);
        assert_eq!(reply(&QUESTION[..11]), None);
        assert_eq!(reply(&[QUESTION.as_slice(), &[9]].concat()), None);
    }
}
