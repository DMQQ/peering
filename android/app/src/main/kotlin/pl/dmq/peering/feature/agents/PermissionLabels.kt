package pl.dmq.peering.feature.agents

import androidx.compose.ui.graphics.vector.ImageVector
import pl.dmq.peering.R
import pl.dmq.peering.wire.AgentPermissionMode

internal fun permissionIcon(mode: AgentPermissionMode): ImageVector = when (mode) {
    AgentPermissionMode.MANUAL -> AgentIcons.hand
    AgentPermissionMode.ACCEPT_EDITS -> AgentIcons.acceptEdits
    AgentPermissionMode.PLAN -> AgentIcons.review
    AgentPermissionMode.AUTO -> AgentIcons.auto
}

internal fun permissionTitle(mode: AgentPermissionMode): Int = when (mode) {
    AgentPermissionMode.MANUAL -> R.string.permission_manual
    AgentPermissionMode.ACCEPT_EDITS -> R.string.permission_accept_edits
    AgentPermissionMode.PLAN -> R.string.permission_plan
    AgentPermissionMode.AUTO -> R.string.permission_auto
}

internal fun permissionDetail(detail: PermissionDetail): Int = when (detail) {
    PermissionDetail.ASKS_BEFORE_ACTING -> R.string.permission_detail_asks
    PermissionDetail.EDITS_WITHOUT_ASKING -> R.string.permission_detail_edits
    PermissionDetail.WORKS_INSIDE_FOLDER -> R.string.permission_detail_folder
    PermissionDetail.PLANS_ONLY -> R.string.permission_detail_plan
    PermissionDetail.REVIEWER_CHECKS -> R.string.permission_detail_reviewer
    PermissionDetail.NEVER_ASKS -> R.string.permission_detail_never
}
