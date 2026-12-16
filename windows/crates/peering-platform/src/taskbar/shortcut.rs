//! The program a `.lnk` shortcut starts, read from the file's bytes (the Shell Link format, MS-SHLLINK). Pinned taskbar
//! shortcuts are tiny files, so this reads only what names the target: the link info's local path, and failing that the relative
//! path string. A shortcut to a packaged (Store) app has neither, and gives `None`.

const HEADER_SIZE: usize = 0x4C;
const HAS_TARGET_ID_LIST: u32 = 1 << 0;
const HAS_LINK_INFO: u32 = 1 << 1;
const HAS_NAME: u32 = 1 << 2;
const HAS_RELATIVE_PATH: u32 = 1 << 3;
const IS_UNICODE: u32 = 1 << 7;
const LOCAL_BASE_PATH_PRESENT: u32 = 1 << 0;
/// A link info header this long or longer also holds the offsets of the Unicode paths.
const UNICODE_OFFSETS_HEADER_SIZE: u32 = 0x24;

/// The path or file name the shortcut starts, or `None` for a file that is not a shortcut or names no target.
pub fn target_of(bytes: &[u8]) -> Option<String> {
    if u32_at(bytes, 0)? as usize != HEADER_SIZE {
        return None;
    }
    let flags = u32_at(bytes, 0x14)?;
    let mut position = HEADER_SIZE;
    if flags & HAS_TARGET_ID_LIST != 0 {
        position = position.checked_add(2)?.checked_add(usize::from(u16_at(bytes, position)?))?;
    }
    let mut local_path = None;
    if flags & HAS_LINK_INFO != 0 {
        let size = u32_at(bytes, position)? as usize;
        local_path = local_path_of(bytes.get(position..position.checked_add(size)?)?);
        position = position.checked_add(size)?;
    }
    if local_path.is_some() {
        return local_path;
    }
    let unicode = flags & IS_UNICODE != 0;
    if flags & HAS_NAME != 0 {
        position = skip_string(bytes, position, unicode)?;
    }
    if flags & HAS_RELATIVE_PATH != 0 {
        return read_string(bytes, position, unicode).filter(|path| !path.is_empty());
    }
    None
}

/// The base path and suffix of a link info block, the Unicode copies when the block has them.
fn local_path_of(info: &[u8]) -> Option<String> {
    let header_size = u32_at(info, 4)?;
    if u32_at(info, 8)? & LOCAL_BASE_PATH_PRESENT == 0 {
        return None;
    }
    let path = if header_size >= UNICODE_OFFSETS_HEADER_SIZE && u32_at(info, 28)? != 0 {
        let base = wide_terminated(info, u32_at(info, 28)? as usize)?;
        base + &wide_terminated(info, u32_at(info, 32)? as usize).unwrap_or_default()
    } else {
        let base = narrow_terminated(info, u32_at(info, 16)? as usize)?;
        base + &narrow_terminated(info, u32_at(info, 24)? as usize).unwrap_or_default()
    };
    Some(path).filter(|path| !path.is_empty())
}

/// A counted string of the string data: a 16-bit character count, then that many characters.
fn read_string(bytes: &[u8], position: usize, unicode: bool) -> Option<String> {
    let count = usize::from(u16_at(bytes, position)?);
    let start = position.checked_add(2)?;
    if unicode {
        let raw = bytes.get(start..start.checked_add(count.checked_mul(2)?)?)?;
        let units: Vec<u16> = raw.chunks_exact(2).map(|pair| u16::from_le_bytes([pair[0], pair[1]])).collect();
        Some(String::from_utf16_lossy(&units))
    } else {
        Some(bytes.get(start..start.checked_add(count)?)?.iter().map(|byte| char::from(*byte)).collect())
    }
}

fn skip_string(bytes: &[u8], position: usize, unicode: bool) -> Option<usize> {
    let count = usize::from(u16_at(bytes, position)?);
    position.checked_add(2)?.checked_add(if unicode { count.checked_mul(2)? } else { count })
}

fn narrow_terminated(bytes: &[u8], start: usize) -> Option<String> {
    let rest = bytes.get(start..)?;
    let end = rest.iter().position(|byte| *byte == 0)?;
    Some(rest[..end].iter().map(|byte| char::from(*byte)).collect())
}

fn wide_terminated(bytes: &[u8], start: usize) -> Option<String> {
    let rest = bytes.get(start..)?;
    let units: Vec<u16> = rest.chunks_exact(2).map(|pair| u16::from_le_bytes([pair[0], pair[1]])).take_while(|unit| *unit != 0).collect();
    Some(String::from_utf16_lossy(&units))
}

fn u16_at(bytes: &[u8], at: usize) -> Option<u16> {
    Some(u16::from_le_bytes(bytes.get(at..at.checked_add(2)?)?.try_into().ok()?))
}

fn u32_at(bytes: &[u8], at: usize) -> Option<u32> {
    Some(u32::from_le_bytes(bytes.get(at..at.checked_add(4)?)?.try_into().ok()?))
}

#[cfg(test)]
mod tests;
