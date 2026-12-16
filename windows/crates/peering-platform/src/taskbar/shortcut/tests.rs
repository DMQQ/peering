use super::*;

fn header(flags: u32) -> Vec<u8> {
    let mut bytes = vec![0u8; HEADER_SIZE];
    bytes[..4].copy_from_slice(&(HEADER_SIZE as u32).to_le_bytes());
    bytes[0x14..0x18].copy_from_slice(&flags.to_le_bytes());
    bytes
}

fn id_list() -> Vec<u8> {
    let mut list = 4u16.to_le_bytes().to_vec();
    list.extend([9, 9, 9, 9]);
    list
}

/// A link info block holding `base` as ANSI, and as UTF-16 too when `wide` is set.
fn link_info(base: &str, wide: bool) -> Vec<u8> {
    let header_size: u32 = if wide { 0x24 } else { 0x1C };
    let mut tail = Vec::new();
    let base_offset = header_size;
    tail.extend(base.bytes());
    tail.push(0);
    let suffix_offset = header_size + tail.len() as u32;
    tail.push(0);
    let (wide_base_offset, wide_suffix_offset) = (header_size + tail.len() as u32, header_size + tail.len() as u32 + base.len() as u32 * 2 + 2);
    if wide {
        for unit in base.encode_utf16().chain([0]) {
            tail.extend(unit.to_le_bytes());
        }
        tail.extend([0, 0]);
    }
    let mut info = Vec::new();
    info.extend((header_size + tail.len() as u32).to_le_bytes());
    info.extend(header_size.to_le_bytes());
    info.extend(LOCAL_BASE_PATH_PRESENT.to_le_bytes());
    info.extend(0u32.to_le_bytes());
    info.extend(base_offset.to_le_bytes());
    info.extend(0u32.to_le_bytes());
    info.extend(suffix_offset.to_le_bytes());
    if wide {
        info.extend(wide_base_offset.to_le_bytes());
        info.extend(wide_suffix_offset.to_le_bytes());
    }
    info.extend(tail);
    info
}

fn counted(text: &str, unicode: bool) -> Vec<u8> {
    let mut bytes = (text.chars().count() as u16).to_le_bytes().to_vec();
    if unicode {
        bytes.extend(text.encode_utf16().flat_map(u16::to_le_bytes));
    } else {
        bytes.extend(text.bytes());
    }
    bytes
}

#[test]
fn the_local_path_of_the_link_info_is_the_target() {
    let mut file = header(HAS_TARGET_ID_LIST | HAS_LINK_INFO);
    file.extend(id_list());
    file.extend(link_info("C:\\Windows\\System32\\notepad.exe", false));
    assert_eq!(target_of(&file).as_deref(), Some("C:\\Windows\\System32\\notepad.exe"));
}

#[test]
fn the_unicode_path_is_preferred_when_the_block_has_one() {
    let mut file = header(HAS_LINK_INFO);
    file.extend(link_info("C:\\Apps\\app.exe", true));
    assert_eq!(target_of(&file).as_deref(), Some("C:\\Apps\\app.exe"));
}

#[test]
fn with_no_link_info_the_relative_path_names_the_program() {
    let mut file = header(HAS_TARGET_ID_LIST | HAS_NAME | HAS_RELATIVE_PATH | IS_UNICODE);
    file.extend(id_list());
    file.extend(counted("a description", true));
    file.extend(counted("..\\..\\Apps\\Tool.exe", true));
    assert_eq!(target_of(&file).as_deref(), Some("..\\..\\Apps\\Tool.exe"));
}

#[test]
fn an_ansi_relative_path_is_read_too() {
    let mut file = header(HAS_RELATIVE_PATH);
    file.extend(counted(".\\tool.exe", false));
    assert_eq!(target_of(&file).as_deref(), Some(".\\tool.exe"));
}

#[test]
fn a_shortcut_with_no_path_anywhere_has_no_target() {
    let mut file = header(HAS_TARGET_ID_LIST);
    file.extend(id_list());
    assert_eq!(target_of(&file), None);
}

#[test]
fn bytes_that_are_not_a_shortcut_or_are_cut_short_give_none() {
    assert_eq!(target_of(&[]), None);
    assert_eq!(target_of(b"not a shortcut at all, only text that is long enough to hold a header of seventy six bytes"), None);
    let mut whole = header(HAS_LINK_INFO);
    whole.extend(link_info("C:\\a.exe", false));
    for cut in 0..whole.len() {
        let _ = target_of(&whole[..cut]);
    }
    assert_eq!(target_of(&whole[..whole.len() - 6]), None);
}
