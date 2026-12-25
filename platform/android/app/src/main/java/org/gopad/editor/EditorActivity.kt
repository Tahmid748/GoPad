package org.gopad.editor

import android.app.Activity
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.provider.OpenableColumns
import android.system.Os
import android.util.Log
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.Toast
import androidx.core.content.FileProvider
import org.godotengine.godot.GodotActivity
import java.io.File
import kotlin.concurrent.thread

/** Godot with GoPad in it, for one project. It runs in a program of its own. */
class EditorActivity : GodotActivity() {
	companion object {
		private const val PROJECT = "project"
		private var used = false // this program has had its one Godot
		private const val FILE_PICKER = 1000 // the number Godot's own FilePicker uses
		private const val SAVE = 1001

		fun open(from: Context, project: File) = Intent(from, EditorActivity::class.java).putExtra(PROJECT, project.path)
			.putExtra(EXTRA_COMMAND_LINE_PARAMS, arrayOf("--editor", "--path", project.path, "--fullscreen", "--edge_to_edge",
				"--log-file", File(Projects.home(from), "logs/gopad.log").path))
	}

	private external fun progress(): Float // in platform/android/gopad_android.cpp

	private val clock = Handler(Looper.getMainLooper())
	private var over: Loading? = null
	private var running = false // Godot draws by now
	private var waited = 0

	override fun onCreate(state: Bundle?) {
		val project = File(intent.getStringExtra(PROJECT) ?: "")
		if (used) { // Android made this screen anew, as it does for a new system look. Godot can't, so open the project again
			Projects.next(this).writeText(project.name)
			leave()
		}
		used = true
		Os.setenv("GOPAD_HOME", Projects.home(this).path, true)
		Os.setenv("GOPAD_NEW", Projects.fresh(this).path, true)
		super.onCreate(state)
		over = Loading(this, Projects.name(project)).also {
			addContentView(it, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
		}
		watch()
	}

	override fun onGodotMainLoopStarted() {
		super.onGodotMainLoopStarted()
		runOnUiThread { running = true; whole() }
	}

	override fun onResume() {
		super.onResume()
		whole()
	}

	override fun onWindowFocusChanged(on: Boolean) {
		super.onWindowFocusChanged(on)
		if (on) whole()
	}

	// The whole screen. GoPad itself stays clear of the camera and round corners.
	private fun whole() {
		godot?.enableEdgeToEdge(true, true)
		godot?.enableImmersiveMode(true, true)
	}

	private fun leave() { // the start screen opens whatever .gopad_next names, or shows every project
		startActivity(Intent(this, StartActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK))
		Process.killProcess(Process.myPid())
	}

	private fun watch() {
		if (Os.getenv("GOPAD_CLOSE") != null) { // this project was left
			leave()
			return
		}
		Os.getenv("GOPAD_SHARE")?.let {
			Os.unsetenv("GOPAD_SHARE")
			send(it.substringBefore('|'), File(it.substringAfter('|')))
		}
		over?.let {
			if (running) {
				waited++
				val part = progress()
				it.to(part, if (part < 0) "" else "Getting pictures, models and sounds ready")
			}
			if (Os.getenv("GOPAD_READY") != null || waited > 240) { // a minute of Godot running without a word from GoPad: show what there is
				over = null
				it.animate().alpha(0f).setDuration(250).withEndAction { (it.parent as? ViewGroup)?.removeView(it) }
			}
		}
		clock.postDelayed(::watch, 250)
	}

	// GoPad asks with GOPAD_SHARE (see file_share.gd): action|file
	private var saving: File? = null
	private fun shared(how: String) = Os.setenv("GOPAD_SHARED", how, true)
	private fun send(action: String, file: File) {
		val type = when (file.extension) {
			"zip" -> "application/zip"
			"apk" -> "application/vnd.android.package-archive"
			else -> "application/octet-stream"
		}
		try {
			if (action == "save") {
				saving = file
				@Suppress("DEPRECATION")
				startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType(type).putExtra(Intent.EXTRA_TITLE, file.name), SAVE)
				return
			}
			val link = FileProvider.getUriForFile(this, "$packageName.fileprovider", file)
			if (action == "install") {
				startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(link, type).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
				shared("done")
				return
			}
			val give = Intent(Intent.ACTION_SEND).setType(type).putExtra(Intent.EXTRA_STREAM, link).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
			give.clipData = ClipData.newRawUri("", link)
			startActivity(Intent.createChooser(give, null))
			shared("done")
		} catch (e: Exception) {
			Log.e("GoPad", "Couldn't $action $file", e)
			shared("failed")
		}
	}

	private fun save(to: Uri?) {
		val file = saving
		saving = null
		if (to == null || file == null) { shared("cancelled"); return }
		thread {
			try {
				contentResolver.openOutputStream(to)!!.use { out -> file.inputStream().use { it.copyTo(out) } }
				shared("done")
			} catch (e: Exception) {
				Log.e("GoPad", "Couldn't save $file", e)
				try { android.provider.DocumentsContract.deleteDocument(contentResolver, to) } catch (e: Exception) { } // half a file
				shared("failed")
			}
		}
	}

	override fun onDestroy() {
		clock.removeCallbacksAndMessages(null)
		super.onDestroy()
	}

	// Android's picker gives links that only this app can read, without a file name. GoPad wants real files, so copy them first.
	override fun onActivityResult(asked: Int, how: Int, data: Intent?) {
		if (asked == SAVE) { save(if (how == Activity.RESULT_OK) data?.data else null); return }
		if (asked != FILE_PICKER || how != Activity.RESULT_OK || data == null) { super.onActivityResult(asked, how, data); return }
		val links = data.clipData?.let { c -> (0 until c.itemCount).mapNotNull { c.getItemAt(it).uri } } ?: listOfNotNull(data.data)
		thread {
			val got = try {
				if (links.size == 1 && android.provider.DocumentsContract.isTreeUri(links[0])) listOf(Projects.bring(this, links[0])) else fetch(links)
			} catch (e: Exception) {
				Log.e("GoPad", "Couldn't bring it in", e)
				runOnUiThread { Toast.makeText(this, (e as? Projects.Refused)?.message ?: "Couldn't copy it. Is this device full?", Toast.LENGTH_LONG).show() }
				emptyList()
			}
			runOnUiThread {
				if (got.isEmpty()) { super.onActivityResult(asked, Activity.RESULT_CANCELED, null); return@runOnUiThread }
				val clip = ClipData.newRawUri("", Uri.parse(got[0].path))
				for (f in got.drop(1)) clip.addItem(ClipData.Item(Uri.parse(f.path)))
				super.onActivityResult(asked, how, Intent().apply { clipData = clip })
			}
		}
	}

	private fun fetch(links: List<Uri>): List<File> {
		val into = File(cacheDir.canonicalFile, "picked").apply { deleteRecursively(); mkdirs() }
		return links.mapIndexed { i, link ->
			val name = contentResolver.query(link, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { if (it.moveToFirst()) it.getString(0) else null }
			val to = File(File(into, "$i").apply { mkdirs() }, (name ?: "file").replace(Regex("[/\\\\]"), "_").trimStart('.').ifEmpty { "file" })
			contentResolver.openInputStream(link)!!.use { from -> to.outputStream().use { from.copyTo(it) } }
			to
		}
	}
}
