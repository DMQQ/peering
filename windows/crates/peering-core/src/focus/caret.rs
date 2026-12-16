//! Where the insertion point is, measured from a character beside it. Mirrors `apple/PeeringKit/Sources/PeeringKit/CaretProbe.swift`.
//! Left to right text is assumed, and offsets are UTF-16 units, as a selection's are.
//!
//! The empty range at the caret is the last thing measured, not the first: programs answer a one character range reliably,
//! while an empty one (all an empty field or the start of a line has) is answered on some reads and not others, and measuring
//! it first swung the phone's picture between the middle of a field and its start.

/// Which side of the stretch measured the insertion point is on.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Side {
    Before,
    After,
}

/// A stretch of the field's text whose bounds are asked for.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Probe {
    pub location: usize,
    pub length: usize,
    pub side: Side,
    /// Spaces between the stretch measured and the insertion point, for a stretch found by looking back past them.
    pub skipped_spaces: usize,
}

const SPACES: [u16; 3] = [0x20, 0x09, 0xA0];
const LINE_BREAKS: [u16; 4] = [0x0A, 0x0D, 0x2028, 0x2029];

/// The stretches to measure, best first. `text` is the field's text when it could be read.
pub fn probes(location: usize, length: usize, text: Option<&str>) -> Vec<Probe> {
    let probe = |location, length, side| Probe { location, length, side, skipped_spaces: 0 };
    // Typing replaces a selection, so the insertion point is where it begins.
    if length > 0 {
        return vec![probe(location, 1, Side::Before), probe(location, length, Side::Before)];
    }
    let units: Option<Vec<u16>> = text.map(|text| text.encode_utf16().collect());
    let mut found = Vec::new();
    // A space is measured badly: programs give a trailing one an empty or misplaced rectangle, which sent the picture to the
    // field's edge until the next character. The last letter before the spaces is measured instead.
    if let Some(letter) = units.as_deref().and_then(|units| letter_before_spaces(units, location)) {
        found.push(Probe { location: letter, length: 1, side: Side::After, skipped_spaces: location - 1 - letter });
    }
    // The character before a line break's end sits on the line above the caret.
    if location > 0 && units.as_deref().is_none_or(|units| !is_line_break(units, location - 1)) {
        found.push(probe(location - 1, 1, Side::After));
    }
    if units.as_deref().is_none_or(|units| location < units.len()) {
        found.push(probe(location, 1, Side::Before));
    }
    found.push(probe(location, 0, Side::Before));
    found
}

/// The insertion point on the bounds (`left, top, width, height`) a program answered for a probe, halfway down its line. Each
/// space skipped is taken to be a third of the line's height wide: close enough to keep the picture still. `None` for bounds
/// with no height, which is how a program says it could not measure.
pub fn point_on(bounds: [f64; 4], side: Side, skipped_spaces: usize) -> Option<(f64, f64)> {
    let [left, top, width, height] = bounds;
    if !bounds.iter().all(|value| value.is_finite()) || height <= 0.0 {
        return None;
    }
    let edge = if side == Side::Before { left } else { left + width };
    Some((edge + skipped_spaces as f64 * height / 3.0, top + height / 2.0))
}

/// The insertion point on the bounds of the selection itself, which is all some programs measure. A collapsed selection's
/// bounds are the caret, a line high and no wider than a hair; a program that answers an empty field with the field's whole
/// frame says nothing about where typing starts. A selection starts at its beginning.
pub fn point_on_selection(bounds: [f64; 4], collapsed: bool) -> Option<(f64, f64)> {
    let [left, top, width, height] = bounds;
    if !bounds.iter().all(|value| value.is_finite()) || height <= 0.0 || (collapsed && width > 2.0) {
        return None;
    }
    Some((left, top + height / 2.0))
}

/// Where typing starts in a field whose text could not be measured at all, such as an empty one: just inside its leading
/// edge, on its first line.
pub fn start_of_field(field: [f64; 4]) -> Option<(f64, f64)> {
    let [left, top, width, height] = field;
    (field.iter().all(|value| value.is_finite()) && height > 0.0).then(|| (left + (width / 2.0).min(6.0), top + (height / 2.0).min(12.0)))
}

/// Whether a caret that could not be measured is taken to be the last one measured in the field: a program misses some reads
/// while it lays out a keystroke, and the field's start standing in on those swung the picture across the field and back. Not
/// once the field is empty, when typing can only start at its beginning.
pub fn keeps_last_caret(text: Option<&str>) -> bool {
    text.is_none_or(|text| !text.is_empty())
}

/// The first rectangle with a height, from UI Automation's flat `left, top, width, height` list. A program that cannot measure
/// answers with rectangles that have none.
pub fn first_bounds(rectangles: &[f64]) -> Option<[f64; 4]> {
    rectangles.chunks_exact(4).find_map(|chunk| {
        let bounds = [chunk[0], chunk[1], chunk[2], chunk[3]];
        (bounds.iter().all(|value| value.is_finite()) && bounds[3] > 0.0).then_some(bounds)
    })
}

/// The offset of the last character that is not a space, when the character just before `location` is one; `None` when it is
/// not, or when only spaces or a line break lie behind it.
fn letter_before_spaces(units: &[u16], location: usize) -> Option<usize> {
    if location == 0 || location > units.len() || !SPACES.contains(&units[location - 1]) {
        return None;
    }
    let letter = units[..location].iter().rposition(|unit| !SPACES.contains(unit))?;
    (!is_line_break(units, letter)).then_some(letter)
}

fn is_line_break(units: &[u16], offset: usize) -> bool {
    units.get(offset).is_some_and(|unit| LINE_BREAKS.contains(unit))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn p(location: usize, length: usize, side: Side, skipped_spaces: usize) -> Probe {
        Probe { location, length, side, skipped_spaces }
    }

    #[test]
    fn a_selection_is_measured_from_where_it_begins() {
        assert_eq!(probes(2, 3, Some("hello world")).first(), Some(&p(2, 1, Side::Before, 0)));
    }

    #[test]
    fn mid_text_the_character_before_is_measured_first() {
        assert_eq!(probes(3, 0, Some("hello")), vec![p(2, 1, Side::After, 0), p(3, 1, Side::Before, 0), p(3, 0, Side::Before, 0)]);
    }

    #[test]
    fn at_the_start_of_a_line_the_break_before_is_skipped() {
        assert_eq!(probes(3, 0, Some("ab\ncd")).first(), Some(&p(3, 1, Side::Before, 0)));
    }

    #[test]
    fn an_empty_field_has_only_the_empty_range() {
        assert_eq!(probes(0, 0, Some("")), vec![p(0, 0, Side::Before, 0)]);
    }

    #[test]
    fn at_the_end_of_the_text_nothing_after_is_measured() {
        assert_eq!(probes(5, 0, Some("hello")), vec![p(4, 1, Side::After, 0), p(5, 0, Side::Before, 0)]);
    }

    #[test]
    fn unread_text_is_measured_on_both_sides() {
        assert_eq!(probes(2, 0, None).len(), 3);
    }

    #[test]
    fn a_caret_after_spaces_is_found_from_the_letter_before_them() {
        assert_eq!(probes(4, 0, Some("hi  ")).first(), Some(&p(1, 1, Side::After, 2)));
    }

    #[test]
    fn spaces_with_nothing_before_them_fall_back_to_the_other_probes() {
        assert!(probes(2, 0, Some("  ")).iter().all(|probe| probe.skipped_spaces == 0));
        assert!(probes(3, 0, Some("a\n  ")).iter().all(|probe| probe.skipped_spaces == 0));
    }

    #[test]
    fn offsets_count_utf16_units_not_characters() {
        let probes = probes(3, 0, Some("a\u{1F600}"));
        assert_eq!(probes.first(), Some(&p(2, 1, Side::After, 0)));
        assert_eq!(probes.len(), 2, "nothing after the end of the text");
    }

    #[test]
    fn the_insertion_point_sits_on_the_side_measured() {
        let bounds = [100.0, 40.0, 8.0, 16.0];
        assert_eq!(point_on(bounds, Side::Before, 0), Some((100.0, 48.0)));
        assert_eq!(point_on(bounds, Side::After, 0), Some((108.0, 48.0)));
    }

    #[test]
    fn spaces_skipped_push_the_caret_on_by_a_third_of_the_line_each() {
        assert_eq!(point_on([10.0, 0.0, 6.0, 30.0], Side::After, 2), Some((36.0, 15.0)));
    }

    #[test]
    fn bounds_without_a_height_or_not_finite_measure_nothing() {
        assert_eq!(point_on([10.0, 0.0, 6.0, 0.0], Side::Before, 0), None);
        assert_eq!(point_on([f64::NAN, 0.0, 6.0, 9.0], Side::Before, 0), None);
    }

    #[test]
    fn the_first_rectangle_with_a_height_is_the_one_measured() {
        let rectangles = [10.0, 20.0, 0.0, 0.0, 100.0, 200.0, 4.0, 18.0, 1.0, 1.0, 1.0, 1.0];
        assert_eq!(first_bounds(&rectangles), Some([100.0, 200.0, 4.0, 18.0]));
        assert_eq!(first_bounds(&[1.0, 2.0, 3.0]), None, "a torn list");
        assert_eq!(first_bounds(&[f64::NAN, 0.0, 1.0, 1.0]), None);
        assert_eq!(first_bounds(&[]), None);
    }

    #[test]
    fn a_collapsed_selections_bounds_are_the_caret() {
        assert_eq!(point_on_selection([461.0, 284.0, 0.0, 18.0], true), Some((461.0, 293.0)));
    }

    #[test]
    fn a_rich_fields_whole_frame_is_no_caret() {
        assert_eq!(point_on_selection([420.0, 277.0, 344.0, 154.0], true), None);
        assert_eq!(point_on_selection([60.0, 167.0, 0.0, 0.0], true), None);
    }

    #[test]
    fn a_selections_bounds_start_at_its_beginning() {
        assert_eq!(point_on_selection([100.0, 200.0, 80.0, 20.0], false), Some((100.0, 210.0)));
    }

    #[test]
    fn an_unmeasured_field_starts_just_inside_its_leading_edge() {
        assert_eq!(start_of_field([200.0, 300.0, 600.0, 24.0]), Some((206.0, 312.0)));
        assert_eq!(start_of_field([0.0, 0.0, 4.0, 8.0]), Some((2.0, 4.0)));
        assert_eq!(start_of_field([0.0, 0.0, 100.0, 0.0]), None);
    }

    #[test]
    fn an_emptied_field_does_not_keep_the_last_caret_and_a_missed_read_in_text_does() {
        assert!(!keeps_last_caret(Some("")));
        assert!(keeps_last_caret(Some("hello")));
        assert!(keeps_last_caret(None));
    }
}
