package pl.dmq.peering.feature.agents.review

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.platform.LocalContext
import pl.dmq.peering.R
import pl.dmq.peering.session.agent.changes.ReviewPromptWords
import pl.dmq.peering.session.agent.changes.ReviewRejectionWords

@Composable
internal fun reviewPromptWords(): ReviewPromptWords {
    val resources = LocalContext.current.resources
    return remember(resources) {
        ReviewPromptWords(
            intro = resources.getString(R.string.review_prompt_intro),
            removedLine = resources.getString(R.string.review_prompt_removed),
            moreLeftOut = { resources.getQuantityString(R.plurals.review_prompt_left_out, it, it) },
        )
    }
}

@Composable
internal fun reviewRejectionWords(): ReviewRejectionWords {
    val resources = LocalContext.current.resources
    val comments = reviewPromptWords()
    return remember(resources, comments) {
        ReviewRejectionWords(
            intro = resources.getString(R.string.rv_prompt_intro),
            why = resources.getString(R.string.rv_prompt_why),
            files = resources.getString(R.string.rv_prompt_files),
            unlisted = { resources.getString(R.string.rv_prompt_unlisted, it) },
            uncommented = resources.getString(R.string.rv_prompt_uncommented),
            comments = comments,
        )
    }
}
