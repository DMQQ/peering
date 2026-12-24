package pl.dmq.peering.feature.files

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import pl.dmq.peering.R
import pl.dmq.peering.ui.theme.PeeringColors

/**
 * The folder's rows under [header] and the arrange row, pulled down to list again. Every state is part of the one
 * scrolling list, so the search field in the header keeps its place and its focus when a filter matches nothing.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun FileList(
    ui: FileListUi,
    presenter: FileListPresenter,
    onPeek: (FileRowUi) -> Unit,
    modifier: Modifier = Modifier,
    bottomInset: Dp = 0.dp,
    header: (@Composable () -> Unit)? = null,
) {
    val slide = rememberFolderSlide(ui.path)
    Box(modifier.fillMaxSize().clipToBounds()) {
        PullToRefreshBox(
            isRefreshing = ui.isRefreshing,
            onRefresh = presenter::refresh,
            modifier = Modifier.fillMaxSize().onSizeChanged(slide.onWidth).graphicsLayer(slide.layer),
        ) {
            LazyColumn(modifier = Modifier.fillMaxSize(), contentPadding = PaddingValues(bottom = bottomInset)) {
                header?.let { item(key = HEADER_KEY) { it() } }
                if (ui.hasEntries) {
                    item(key = ARRANGE_KEY) { FileArrangeRow(ui.arrangement, presenter::setArrangement, Modifier.padding(bottom = 4.dp)) }
                }
                folder(ui, presenter, onPeek)
            }
        }
    }
}

private fun LazyListScope.folder(ui: FileListUi, presenter: FileListPresenter, onPeek: (FileRowUi) -> Unit) {
    val waiting = ui.status == FileListStatus.LOADING || ui.status == FileListStatus.OFFLINE
    if (!ui.isPlain && ui.canGoUp && !waiting) {
        item(key = UP_KEY) {
            UpRow(onClick = { presenter.up() })
            if (ui.status != FileListStatus.CONTENT || ui.entries.isNotEmpty()) RowDivider()
        }
    }
    when (ui.status) {
        FileListStatus.CONTENT -> rows(ui, presenter, onPeek)
        FileListStatus.LOADING, FileListStatus.OFFLINE, FileListStatus.ERROR -> item {
            FileListMessage(ui, onRetry = presenter::refresh, modifier = Modifier.fillMaxWidth().heightIn(min = 280.dp))
        }
        else -> item { FileStateBlock(ui) }
    }
}

private fun LazyListScope.rows(ui: FileListUi, presenter: FileListPresenter, onPeek: (FileRowUi) -> Unit) {
    val offersRun = ui.canUseShell && !ui.isPlain
    itemsIndexed(ui.entries, key = { _, row -> row.name }) { index, row ->
        if (index > 0) RowDivider()
        FileEntryRow(
            row,
            plain = ui.isPlain,
            onClick = { presenter.tap(row) },
            onLongClick = { if (ui.isSelecting) presenter.toggleSelected(row) else onPeek(row) },
            onRun = if (offersRun && row.entry.isExecutable && !row.isFolder) ({ presenter.beginRun(row.entry) }) else null,
        )
    }
    if (ui.isTruncated) {
        item {
            if (ui.entries.isNotEmpty()) RowDivider()
            Text(
                stringResource(R.string.files_truncated),
                style = MaterialTheme.typography.bodySmall,
                color = PeeringColors.faint,
                modifier = Modifier.padding(horizontal = 16.dp, vertical = 12.dp),
            )
        }
    }
}

/** The iPhone's divider: white at 7 percent, edge to edge. */
@Composable
private fun RowDivider() {
    HorizontalDivider(thickness = Dp.Hairline, color = PeeringColors.ink.copy(alpha = 0.07f))
}

private const val UP_KEY = ".."
private const val HEADER_KEY = "/header"
private const val ARRANGE_KEY = "/arrange"
