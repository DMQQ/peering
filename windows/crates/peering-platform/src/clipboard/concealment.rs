//! How a Windows program says that what it copied is a secret. The first mark is an older convention between clipboard
//! managers; Microsoft documents the others under "Cloud Clipboard and Clipboard History Formats".

/// A registered clipboard format that marks a copy as not to be kept.
pub struct SecretMark {
    pub format_name: &'static str,
    counts: Counts,
}

enum Counts {
    /// By being there, whatever it holds.
    Present,
    /// Only as a DWORD of zero: the same format holding one asks for the copy to be kept.
    Zero,
}

pub const SECRET_MARKS: [SecretMark; 4] = [
    SecretMark { format_name: "Clipboard Viewer Ignore", counts: Counts::Present },
    SecretMark { format_name: "ExcludeClipboardContentFromMonitorProcessing", counts: Counts::Present },
    SecretMark { format_name: "CanIncludeInClipboardHistory", counts: Counts::Zero },
    SecretMark { format_name: "CanUploadToCloudClipboard", counts: Counts::Zero },
];

impl SecretMark {
    /// For a format that is on the clipboard. `data` is what it holds, `None` when that could not be read. The block may be
    /// longer than what was stored in it, since Windows rounds an allocation up.
    pub fn conceals(&self, data: Option<&[u8]>) -> bool {
        match self.counts {
            Counts::Present => true,
            Counts::Zero => data.and_then(|bytes| bytes.first_chunk()).is_some_and(|word| u32::from_le_bytes(*word) == 0),
        }
    }
}
