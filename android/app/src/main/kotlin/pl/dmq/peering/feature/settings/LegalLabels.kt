package pl.dmq.peering.feature.settings

import androidx.annotation.StringRes
import pl.dmq.peering.R

@StringRes
internal fun LegalDocument.labelRes(): Int = when (this) {
    LegalDocument.OpenSource -> R.string.settings_legal_open_source
}

@StringRes
internal fun LegalDocument.bodyRes(): Int = when (this) {
    LegalDocument.OpenSource -> R.string.legal_open_source_body
}
