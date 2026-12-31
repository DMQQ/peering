package pl.dmq.peering.session.storage

/** What a write does over a stored value that is damaged. */
enum class DamagedValue {
    /** Copies it aside first. */
    KEEP_ASIDE,

    /** Writes nothing: replacing the value would be taken for a decision only the user can make. */
    REFUSE,

    /** Replaces it with no copy: the damaged bytes may hold a secret. */
    DISCARD,
}
