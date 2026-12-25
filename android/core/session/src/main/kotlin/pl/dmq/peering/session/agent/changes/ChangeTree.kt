package pl.dmq.peering.session.agent.changes

/** A project's files as an expandable tree, with the changed ones marked. A changed path the listing lacks is added. */
class ChangeTree(paths: List<String>, private val changed: Set<String>) {
    /** [changedCount] is how many changed files lie at or beneath the row. */
    data class Row(
        val path: String,
        val name: String,
        val depth: Int,
        val isFolder: Boolean,
        val changedCount: Int,
        val isExpanded: Boolean,
    )

    private class Node(val name: String, val path: String, val isFolder: Boolean) {
        val children = mutableListOf<Node>()
        var changedCount = 0
    }

    private val root = Node("", "", isFolder = true)
    private val folders = mutableListOf<Node>()

    init {
        val index = hashMapOf("" to root)
        for (path in (paths.toSet() + changed).sorted()) {
            val parts = path.split('/').filter { it.isNotEmpty() }
            var parent = root
            var built = ""
            parts.forEachIndexed { offset, part ->
                built = if (built.isEmpty()) part else "$built/$part"
                val into = parent
                parent = index.getOrPut(built) {
                    Node(part, built, isFolder = offset < parts.lastIndex).also {
                        into.children += it
                        if (it.isFolder) folders += it
                    }
                }
                if (path in changed) parent.changedCount++
            }
        }
        sort(root)
    }

    /** Folders that hold a change, so the first look already shows every edited file. */
    val foldersWithChanges: Set<String> get() = folders.filter { it.changedCount > 0 }.map { it.path }.toSet()

    /** Every folder, for a search that should show its matches without the reader opening each one. */
    val allFolders: Set<String> get() = folders.map { it.path }.toSet()

    fun rows(expanded: Set<String>): List<Row> {
        val rows = mutableListOf<Row>()
        fun visit(node: Node, depth: Int) {
            for (child in node.children) {
                val open = child.isFolder && child.path in expanded
                rows += Row(child.path, child.name, depth, child.isFolder, child.changedCount, open)
                if (open) visit(child, depth + 1)
            }
        }
        visit(root, 0)
        return rows
    }

    private fun sort(node: Node) {
        node.children.sortWith(compareBy<Node> { !it.isFolder }.thenBy(NaturalOrder) { it.name })
        node.children.forEach(::sort)
    }
}
