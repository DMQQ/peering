//! The Windows version the host reports in its hello, read from the registry's `CurrentVersion` key.

#[cfg(windows)]
const CURRENT_VERSION_KEY: &str = r"HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion";

/// `major.minor.build` from the output of `reg query` on the `CurrentVersion` key, or `None` when a part is missing.
/// The two version numbers are printed in hexadecimal, the build number in decimal.
pub fn system_version_from_registry_dump(dump: &str) -> Option<String> {
    let major = u32::from_str_radix(value_of(dump, "CurrentMajorVersionNumber")?.trim_start_matches("0x"), 16).ok()?;
    let minor = u32::from_str_radix(value_of(dump, "CurrentMinorVersionNumber")?.trim_start_matches("0x"), 16).ok()?;
    let build: u32 = value_of(dump, "CurrentBuildNumber")?.parse().ok()?;
    Some(format!("{major}.{minor}.{build}"))
}

fn value_of<'a>(dump: &'a str, name: &str) -> Option<&'a str> {
    dump.lines().find_map(|line| {
        let mut parts = line.split_whitespace();
        (parts.next()? == name).then(|| parts.nth(1)).flatten()
    })
}

/// Runs `reg query` once at start up, without a console window and for at most two seconds. `None` when it cannot run or
/// does not finish, which leaves the field out of the hello.
#[cfg(windows)]
pub fn current_system_version() -> Option<String> {
    let dump = crate::tools::run_capture(&crate::tools::system_tool("reg"), &["query", CURRENT_VERSION_KEY], std::time::Duration::from_secs(2))?;
    system_version_from_registry_dump(&dump)
}

#[cfg(not(windows))]
pub fn current_system_version() -> Option<String> {
    None
}

#[cfg(test)]
mod tests {
    use super::system_version_from_registry_dump;

    const DUMP: &str = "\r\nHKEY_LOCAL_MACHINE\\SOFTWARE\\Microsoft\\Windows NT\\CurrentVersion\r\n    ProductName    REG_SZ    Windows 11 Pro\r\n    CurrentBuildNumber    REG_SZ    22631\r\n    CurrentMajorVersionNumber    REG_DWORD    0xa\r\n    CurrentMinorVersionNumber    REG_DWORD    0x0\r\n";

    #[test]
    fn the_version_is_built_from_the_hexadecimal_and_decimal_values() {
        assert_eq!(system_version_from_registry_dump(DUMP).as_deref(), Some("10.0.22631"));
    }

    #[test]
    fn a_dump_missing_a_part_gives_no_version() {
        assert_eq!(system_version_from_registry_dump("    CurrentBuildNumber    REG_SZ    22631\r\n"), None);
        assert_eq!(system_version_from_registry_dump(""), None);
    }
}
