package org.gopad.editor

import android.content.Context
import android.net.Uri
import android.provider.DocumentsContract
import android.util.Log
import org.json.JSONObject
import java.io.File
import java.util.Calendar
import java.util.zip.ZipException
import java.util.zip.ZipFile
import java.util.zip.ZipInputStream

/** Finding, making, copying and preparing projects. The same rules as platform/ios/gopad_start.mm. */
object Projects {
	val KINDS = arrayOf("3D game", "2D game", "Island sample", "Empty")
	val PICTURES = arrayOf("3d", "2d", "island", "")
	val ABOUT = arrayOf("Physics, animation, lights and more", "Tiles, coins, slimes and springs", "A small finished game to take apart", "Nothing in it yet")
	val TEMPLATES = PICTURES.count { it != "" } // the ones with a picture. They come first, and are also on the first screen
	fun picture(c: Context, i: Int) = File(kit(c), "addons/gopad/icons/${PICTURES[i]}.webp")
	private const val PLUGIN = "\"res://addons/gopad/plugin.cfg\""

	// Godot follows links in paths, so GoPad has to use the same, real ones.
	fun home(c: Context) = File(c.filesDir.canonicalFile, "Projects").apply { mkdirs() }
	fun kit(c: Context) = File(c.filesDir.canonicalFile, "kit") // GoPad itself and what new projects start from
	fun fresh(c: Context) = File(kit(c), "new")
	fun next(c: Context) = File(home(c), ".gopad_next") // GoPad writes here which project to open next
	private fun memory(c: Context) = c.getSharedPreferences("gopad", Context.MODE_PRIVATE)
	private fun build(c: Context) = c.packageManager.getPackageInfo(c.packageName, 0).lastUpdateTime.toString()
	private fun project(d: File) = File(d, "project.godot")

	/** Takes GoPad's own files out of the app, once after each update. */
	fun unpack(c: Context) {
		if (memory(c).getString("kit", "") == build(c) && kit(c).isDirectory) return
		val half = File(kit(c).path + ".new")
		half.deleteRecursively()
		ZipInputStream(c.assets.open("kit.zip").buffered()).use { zip ->
			while (true) {
				val e = zip.nextEntry ?: break
				val to = File(half, e.name)
				if (e.isDirectory) { to.mkdirs(); continue }
				to.parentFile?.mkdirs()
				to.outputStream().use { zip.copyTo(it) }
			}
		}
		kit(c).deleteRecursively()
		check(half.renameTo(kit(c))) { "Couldn't place GoPad's files" }
		memory(c).edit().putString("kit", build(c)).commit()
	}

	/** The sample, once: deleting it stays deleted. */
	fun sample(c: Context) {
		if (memory(c).getBoolean("sampled", false)) return
		val island = File(home(c), "Island")
		if (project(island).isFile || (put(File(fresh(c), "Island sample"), island) && prepare(c, island))) memory(c).edit().putBoolean("sampled", true).apply()
	}

	private fun put(from: File, to: File, skip: Set<String> = emptySet()): Boolean {
		val half = File(to.path + ".new") // so stopping half way never leaves half a folder behind
		return try {
			half.deleteRecursively()
			copy(from, half, skip)
			to.deleteRecursively()
			half.renameTo(to)
		} catch (e: Exception) {
			Log.e("GoPad", "Couldn't copy $from", e)
			half.deleteRecursively()
			false
		}
	}

	private fun copy(from: File, to: File, skip: Set<String>) {
		if (!from.isDirectory) { from.copyTo(to, true); return }
		check(to.isDirectory || to.mkdirs()) { "Couldn't make $to" }
		for (f in from.listFiles() ?: emptyArray()) if (f.name !in skip) copy(f, File(to, f.name), skip)
	}

	private fun line(what: String) = Regex("^$what", RegexOption.MULTILINE)
	private fun text(d: File) = try { project(d).readText() } catch (e: Exception) { "" }
	private fun save(d: File, t: String): Boolean {
		val half = File(d, "project.godot.new")
		return try { half.writeText(t); half.renameTo(project(d)) } catch (e: Exception) { half.delete(); false }
	}

	fun name(d: File): String {
		val found = line("config/name=\"(.*)\"\\s*$").find(text(d))?.groupValues?.get(1)?.replace("\\\"", "\"")?.replace("\\\\", "\\")
		return if (found.isNullOrEmpty()) d.name else found
	}

	fun rename(d: File, name: String): Boolean {
		val t = text(d)
		if (t == "") return false
		val new = "config/name=\"" + name.replace("\\", "\\\\").replace("\"", "\\\"") + "\""
		val at = line("config/name=.*$").find(t)
		val section = line("\\[application]").find(t)
		return save(d, when {
			at != null -> t.replaceRange(at.range, new)
			section != null -> t.replaceRange(section.range, "[application]\n\n$new")
			else -> "$t\n[application]\n\n$new\n"
		})
	}

	fun free(c: Context, name: String): File {
		val clean = name.map { if (it in "/\\:*?\"<>|" || it.isISOControl()) ' ' else it }.joinToString("").trim('.', ' ').take(80).ifEmpty { "Project" }
		var to = File(home(c), clean)
		var i = 2
		while (to.exists()) to = File(home(c), "$clean ${i++}")
		return to
	}

	fun hasGoPad(d: File) = File(d, "addons/gopad/plugin.cfg").isFile

	/** Why GoPad can't open it, or null. */
	fun trouble(d: File): String? {
		val t = text(d)
		val version = line("config_version=(\\d+)").find(t)?.groupValues?.get(1)?.toIntOrNull() ?: 0
		if (version < 5) return "It was made with Godot 3. Open it once in Godot 4 on a computer first."
		return if (line("config/features=.*\"C#\"").containsMatchIn(t)) "It uses C#, which GoPad Engine can't run." else null
	}

	/** Gives a project this app's GoPad and switches it on. Touches nothing else in it. */
	fun prepare(c: Context, d: File): Boolean {
		val builds = JSONObject(memory(c).getString("builds", "{}")!!)
		if (!hasGoPad(d) || builds.optString(d.name) != build(c)) {
			if (!put(File(kit(c), "addons/gopad"), File(d, "addons/gopad"))) return false
			memory(c).edit().putString("builds", builds.put(d.name, build(c)).toString()).apply()
		}
		val t = text(d)
		if (t == "") return false
		if (PLUGIN in t) return true
		val at = line("enabled=PackedStringArray\\(").find(t) ?: return save(d, "$t\n\n[editor_plugins]\n\nenabled=PackedStringArray($PLUGIN)\n")
		val end = at.range.last + 1
		return save(d, t.substring(0, end) + PLUGIN + (if (t.startsWith(")", end)) "" else ", ") + t.substring(end))
	}

	fun make(c: Context, kind: String, name: String): File? {
		val to = free(c, name)
		return if (put(File(fresh(c), kind), to) && rename(to, name)) to else null
	}

	fun duplicate(c: Context, d: File, name: String): File? {
		val to = free(c, name)
		if (!put(d, to, setOf(".godot", ".git"))) return null // Godot makes .godot again
		rename(to, name)
		return to
	}

	/** Copies a project's folder that was picked with Android's own picker. Returns it, or throws with words to show. */
	fun bring(c: Context, tree: Uri): File {
		val top = DocumentsContract.getTreeDocumentId(tree)
		if (children(c, tree, top).none { it.name == "project.godot" }) throw Refused("There is no Godot project in that folder. Pick the one with project.godot in it.")
		val called = c.contentResolver.query(DocumentsContract.buildDocumentUriUsingTree(tree, top), arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME), null, null, null)
			?.use { if (it.moveToFirst()) it.getString(0) else null }
		val to = free(c, called ?: "Project")
		val half = File(to.path + ".new")
		try {
			half.deleteRecursively()
			fetch(c, tree, top, half)
			trouble(half)?.let { throw Refused(it) }
			check(half.renameTo(to))
			return to
		} catch (e: Exception) {
			half.deleteRecursively()
			throw e
		}
	}

	/** Unpacks a project's ZIP that was picked with Android's own picker. The same rules as project_archive.gd. */
	fun unzip(c: Context, link: Uri): File {
		val called = c.contentResolver.query(link, arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME), null, null, null)?.use { if (it.moveToFirst()) it.getString(0) else null }
		val copy = File(c.cacheDir, "opening.zip") // finding the project needs the list at the end of the file
		var half: File? = null
		try {
			c.contentResolver.openInputStream(link)!!.use { from -> copy.outputStream().use { from.copyTo(it) } }
			ZipFile(copy).use { zip ->
				val all = zip.entries().toList().filter { !it.isDirectory }
				val top = all.map { it.name }.filter { it.substringAfterLast('/') == "project.godot" && "addons/" !in it }.map { it.removeSuffix("project.godot") }.minByOrNull { t -> t.count { it == '/' } }
					?: throw Refused("There is no Godot project in that ZIP file.")
				val inside = all.filter { it.name.startsWith(top) }
				if (inside.any { unsafe(it.name.removePrefix(top)) }) throw Refused(OUTSIDE)
				val to = free(c, top.trimEnd('/').substringAfterLast('/').ifEmpty { (called ?: "Project").substringBeforeLast('.') })
				half = File(to.path + ".new").apply { deleteRecursively() }
				for (e in inside) {
					val name = e.name.removePrefix(top)
					if (name.startsWith(".godot/") || name.startsWith(".git/")) continue
					val file = File(half!!, name)
					file.parentFile?.mkdirs()
					zip.getInputStream(e).use { from -> file.outputStream().use { from.copyTo(it) } }
				}
				trouble(half!!)?.let { throw Refused(it) }
				check(half!!.renameTo(to))
				return to
			}
		} catch (e: ZipException) { // Android itself also refuses paths that lead outside
			throw Refused(if (e.message?.contains("Invalid zip entry path") == true) OUTSIDE else "That isn't a ZIP file, or it is damaged.")
		} finally {
			half?.deleteRecursively() // already renamed when all went well
			copy.delete()
		}
	}

	private const val OUTSIDE = "That ZIP file would put files outside the project, so it wasn't opened."
	private fun unsafe(name: String) = name.startsWith("/") || "\\" in name || ":" in name || ".." in name.split("/")

	class Refused(why: String) : Exception(why)
	private class Child(val id: String, val name: String, val folder: Boolean)

	private fun children(c: Context, tree: Uri, id: String): List<Child> {
		val out = ArrayList<Child>()
		val columns = arrayOf(DocumentsContract.Document.COLUMN_DOCUMENT_ID, DocumentsContract.Document.COLUMN_DISPLAY_NAME, DocumentsContract.Document.COLUMN_MIME_TYPE)
		c.contentResolver.query(DocumentsContract.buildChildDocumentsUriUsingTree(tree, id), columns, null, null, null)?.use {
			while (it.moveToNext()) out.add(Child(it.getString(0), it.getString(1) ?: continue, it.getString(2) == DocumentsContract.Document.MIME_TYPE_DIR))
		}
		return out
	}

	private fun fetch(c: Context, tree: Uri, id: String, to: File) {
		check(to.mkdirs())
		for (f in children(c, tree, id)) {
			if (f.name in setOf(".godot", ".git", "..", ".") || "/" in f.name) continue
			if (f.folder) fetch(c, tree, f.id, File(to, f.name))
			else c.contentResolver.openInputStream(DocumentsContract.buildDocumentUriUsingTree(tree, f.id))!!.use { i -> File(to, f.name).outputStream().use { i.copyTo(it) } }
		}
	}

	fun opened(c: Context, d: File) = memory(c).edit().putLong("opened " + d.name, System.currentTimeMillis()).apply()
	private fun whenOpened(c: Context, d: File) = memory(c).getLong("opened " + d.name, 0)
	fun forget(c: Context, d: File) = memory(c).edit().remove("opened " + d.name).apply()

	fun list(c: Context): List<File> = (home(c).listFiles() ?: emptyArray()).filter { !it.name.endsWith(".new") && project(it).isFile }
		.sortedWith(compareByDescending<File> { whenOpened(c, it) }.thenBy { it.name.lowercase() })

	fun daysAgo(c: Context, d: File): String {
		val t = whenOpened(c, d)
		if (t == 0L) return "Not opened yet"
		val today = Calendar.getInstance().apply { for (f in intArrayOf(Calendar.HOUR_OF_DAY, Calendar.MINUTE, Calendar.SECOND, Calendar.MILLISECOND)) set(f, 0) }.timeInMillis
		if (t >= today) return "Today"
		val days = (today - t) / 86400000 + 1
		return if (days == 1L) "Yesterday" else "$days days ago"
	}
}
