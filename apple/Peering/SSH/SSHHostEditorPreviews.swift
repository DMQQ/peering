#if DEBUG
import SSHCore
import SwiftUI

#Preview("Host editor, new server") {
    SSHHostEditor(existing: nil, credential: nil, hasStoredPasscode: false, onSave: { _, _ in })
}

#Preview("Host editor, saved server with forwards") {
    SSHHostEditor(
        existing: TerminalPreviewData.hosts[0],
        credential: nil,
        hasStoredPasscode: false,
        onSave: { _, _ in }
    )
}

#Preview("Host editor, passcode lock set") {
    SSHHostEditor(
        existing: TerminalPreviewData.hosts[1],
        credential: nil,
        hasStoredPasscode: true,
        onSave: { _, _ in }
    )
}
#endif
