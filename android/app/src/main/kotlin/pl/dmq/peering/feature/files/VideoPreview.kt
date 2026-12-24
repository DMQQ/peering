package pl.dmq.peering.feature.files

import android.net.Uri
import android.widget.MediaController
import android.widget.VideoView
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import pl.dmq.peering.R
import pl.dmq.peering.ui.theme.PeeringColors
import pl.dmq.peering.ui.theme.PeeringText

/** A video of any size the download moves: fetched whole, then played by the system's player. */
@Composable
internal fun VideoPreview(ui: FilePreviewUi, content: PreviewContent.Video, presenter: FilePreviewPresenter, modifier: Modifier) {
    val video by presenter.video.collectAsState()
    LaunchedEffect(ui.path) { presenter.play(ui.path) }
    val shown = video?.takeIf { it.path == ui.path }
    val file = shown?.file
    when {
        file != null -> Box(modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            AndroidView(
                factory = { context ->
                    VideoView(context).apply {
                        setMediaController(MediaController(context).also { it.setAnchorView(this) })
                        setVideoURI(Uri.parse(file))
                        start()
                    }
                },
                modifier = Modifier.fillMaxWidth(),
                onRelease = VideoView::stopPlayback,
            )
        }
        shown?.isFailed == true -> PreviewNotice(stringResource(R.string.preview_download_failed), PeeringColors.muted, modifier)
        else -> Column(
            modifier.fillMaxSize(),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(10.dp, Alignment.CenterVertically),
        ) {
            CircularProgressIndicator(Modifier.size(18.dp), strokeWidth = 2.dp, color = PeeringColors.ink)
            val running = ui.download as? DownloadStatus.Running
            val line = running?.fraction?.let { stringResource(R.string.preview_downloading, (it * 100).toInt()) }
                ?: stringResource(R.string.preview_loading_size, fileSizeLabel(content.totalBytes))
            Text(line, style = PeeringText.subheadline, color = PeeringColors.muted)
        }
    }
}
