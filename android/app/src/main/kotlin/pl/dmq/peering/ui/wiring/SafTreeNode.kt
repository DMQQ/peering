package pl.dmq.peering.ui.wiring

import android.content.ContentResolver
import android.net.Uri
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import pl.dmq.peering.session.files.UploadNode
import java.io.IOException

/** A document under a folder the person picked in the system picker. */
internal class SafTreeNode private constructor(
    private val resolver: ContentResolver,
    private val tree: Uri,
    private val documentId: String,
    override val name: String,
    override val isFolder: Boolean,
    override val bytes: Long,
) : UploadNode {
    override val source: String get() = DocumentsContract.buildDocumentUriUsingTree(tree, documentId).toString()

    override fun children(): List<UploadNode> =
        query(resolver, tree, DocumentsContract.buildChildDocumentsUriUsingTree(tree, documentId))

    companion object {
        private val columns = arrayOf(Document.COLUMN_DOCUMENT_ID, Document.COLUMN_DISPLAY_NAME, Document.COLUMN_MIME_TYPE, Document.COLUMN_SIZE)

        /** Null when the chosen folder cannot be read. */
        fun root(resolver: ContentResolver, tree: Uri): SafTreeNode? {
            val document = DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
            return query(resolver, tree, document).firstOrNull()
        }

        private fun query(resolver: ContentResolver, tree: Uri, uri: Uri): List<SafTreeNode> {
            val cursor = resolver.query(uri, columns, null, null, null) ?: throw IOException("the folder cannot be read")
            return cursor.use {
                generateSequence { if (it.moveToNext()) it else null }
                    .map { row ->
                        val isFolder = row.getString(2) == Document.MIME_TYPE_DIR
                        SafTreeNode(resolver, tree, row.getString(0), row.getString(1).orEmpty(), isFolder, if (row.isNull(3)) 0 else row.getLong(3))
                    }
                    .toList()
            }
        }
    }
}
