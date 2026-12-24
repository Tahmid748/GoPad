package org.gopad.editor

import android.database.Cursor
import android.database.MatrixCursor
import android.os.CancellationSignal
import android.os.ParcelFileDescriptor
import android.provider.DocumentsContract.Document
import android.provider.DocumentsContract.Root
import android.provider.DocumentsProvider
import android.webkit.MimeTypeMap
import java.io.File
import java.io.FileNotFoundException

/** Shows your projects as a place in Android's Files app, so you can put files in them and take them out. */
class FilesProvider : DocumentsProvider() {
	private val rootColumns = arrayOf(Root.COLUMN_ROOT_ID, Root.COLUMN_TITLE, Root.COLUMN_SUMMARY, Root.COLUMN_ICON, Root.COLUMN_FLAGS, Root.COLUMN_DOCUMENT_ID, Root.COLUMN_AVAILABLE_BYTES)
	private val columns = arrayOf(Document.COLUMN_DOCUMENT_ID, Document.COLUMN_DISPLAY_NAME, Document.COLUMN_MIME_TYPE, Document.COLUMN_FLAGS, Document.COLUMN_SIZE, Document.COLUMN_LAST_MODIFIED)

	override fun onCreate() = true
	private fun top() = Projects.home(context!!)

	// A document's id is its path inside the projects folder, and "." is that folder.
	private fun file(id: String): File {
		val f = File(top(), id).canonicalFile
		if (f != top() && !f.path.startsWith(top().path + "/")) throw FileNotFoundException(id)
		return f
	}
	private fun id(f: File) = if (f == top()) "." else f.path.removePrefix(top().path + "/")
	private fun kind(f: File) = if (f.isDirectory) Document.MIME_TYPE_DIR else MimeTypeMap.getSingleton().getMimeTypeFromExtension(f.extension.lowercase()) ?: "application/octet-stream"

	private fun add(to: MatrixCursor, f: File) {
		var can = if (f.isDirectory) Document.FLAG_DIR_SUPPORTS_CREATE else Document.FLAG_SUPPORTS_WRITE
		if (f != top()) can = can or Document.FLAG_SUPPORTS_DELETE or Document.FLAG_SUPPORTS_RENAME
		to.newRow().add(Document.COLUMN_DOCUMENT_ID, id(f)).add(Document.COLUMN_DISPLAY_NAME, if (f == top()) "GoPad Engine" else f.name)
			.add(Document.COLUMN_MIME_TYPE, kind(f)).add(Document.COLUMN_FLAGS, can).add(Document.COLUMN_SIZE, f.length()).add(Document.COLUMN_LAST_MODIFIED, f.lastModified())
	}

	override fun queryRoots(want: Array<String>?): Cursor = MatrixCursor(want ?: rootColumns).apply {
		newRow().add(Root.COLUMN_ROOT_ID, "projects").add(Root.COLUMN_TITLE, "GoPad Engine").add(Root.COLUMN_SUMMARY, "Your projects").add(Root.COLUMN_ICON, R.mipmap.icon)
			.add(Root.COLUMN_FLAGS, Root.FLAG_SUPPORTS_CREATE or Root.FLAG_SUPPORTS_IS_CHILD).add(Root.COLUMN_DOCUMENT_ID, ".").add(Root.COLUMN_AVAILABLE_BYTES, top().usableSpace)
	}
	override fun queryDocument(id: String, want: Array<String>?): Cursor = MatrixCursor(want ?: columns).also { c ->
		val f = file(id); if (!f.exists()) throw FileNotFoundException(id)
		add(c, f)
	}
	override fun queryChildDocuments(id: String, want: Array<String>?, order: String?): Cursor = MatrixCursor(want ?: columns).also { c -> file(id).listFiles()?.forEach { add(c, it) } }
	override fun openDocument(id: String, mode: String, stop: CancellationSignal?): ParcelFileDescriptor = ParcelFileDescriptor.open(file(id), ParcelFileDescriptor.parseMode(mode))
	override fun isChildDocument(parent: String, child: String) = file(child).path.startsWith(file(parent).path + "/")
	override fun getDocumentType(id: String) = kind(file(id))

	override fun createDocument(parent: String, mime: String, name: String): String {
		val folder = file(parent); val whole = File(name).name; val stem = whole.substringBeforeLast("."); val end = whole.removePrefix(stem)
		var f = File(folder, whole); var i = 2
		while (f.exists()) f = File(folder, "$stem ${i++}$end")
		if (!(if (mime == Document.MIME_TYPE_DIR) f.mkdir() else f.createNewFile())) throw FileNotFoundException(name)
		return id(f)
	}
	override fun deleteDocument(id: String) { if (id == "." || file(id) == top() || !file(id).deleteRecursively()) throw FileNotFoundException(id) }
	override fun renameDocument(id: String, name: String): String {
		val from = file(id); val to = File(from.parentFile, File(name).name)
		if (from == top() || to.exists() || !from.renameTo(to)) throw FileNotFoundException(name)
		return id(to)
	}
}
