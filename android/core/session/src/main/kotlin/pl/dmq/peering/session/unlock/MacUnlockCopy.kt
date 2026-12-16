package pl.dmq.peering.session.unlock

/** What the sheet's main button does, decided without a screen. */
enum class MacUnlockPrimary {
    /** No password saved, or nothing to confirm it with: the button opens the password field, or sends what was typed. */
    EnterPassword,

    /** A saved password, released by the device's own unlock. */
    UseSavedPassword,
}

object MacUnlockCopy {
    fun primary(hasSavedPassword: Boolean, deviceUnlockAvailable: Boolean): MacUnlockPrimary =
        if (hasSavedPassword && deviceUnlockAvailable) MacUnlockPrimary.UseSavedPassword else MacUnlockPrimary.EnterPassword
}
