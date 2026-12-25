package org.gopad.editor

import android.app.Activity
import android.app.AlertDialog
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.os.Bundle
import android.text.InputType
import android.view.Gravity
import android.view.Menu
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.widget.BaseAdapter
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.GridView
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.PopupMenu
import androidx.core.view.ViewCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import java.io.File
import kotlin.concurrent.thread

/** The first thing GoPad shows: your projects. */
class StartActivity : Activity() {
	private val pick = 7
	private val pickZip = 8
	private lateinit var top: FrameLayout
	private lateinit var grid: GridView
	private var list = listOf<File>()
	private val pictures = HashMap<String, Pair<Long, Bitmap?>>()
	private var opening = false

	override fun onCreate(state: Bundle?) {
		super.onCreate(state)
		WindowCompat.setDecorFitsSystemWindows(window, false)
		WindowCompat.getInsetsController(window, window.decorView).apply { isAppearanceLightStatusBars = false; isAppearanceLightNavigationBars = false }
		val head = LinearLayout(this).apply {
			gravity = Gravity.CENTER_VERTICAL
			addView(ImageView(context).apply { setImageResource(R.drawable.logo) }, LinearLayout.LayoutParams(dp(44), dp(44)).apply { marginEnd = dp(12) })
			addView(words("GoPad Engine", if (resources.configuration.screenWidthDp < 500) 22f else 30f, INK, true).apply { maxLines = 1 }, LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f))
			addView(words("Bring one in", 16f, INK, true).apply {
				background = box(FIELD); setPadding(dp(16), 0, dp(16), 0); gravity = Gravity.CENTER; minHeight = dp(48); isFocusable = true
				setOnClickListener { bring() }
			})
		}
		grid = GridView(this).apply {
			horizontalSpacing = dp(14); verticalSpacing = dp(14); stretchMode = GridView.STRETCH_COLUMN_WIDTH; clipToPadding = false
			selector = android.graphics.drawable.ColorDrawable(Color.TRANSPARENT); adapter = cards; isVerticalScrollBarEnabled = false
		}
		val page = LinearLayout(this).apply {
			orientation = LinearLayout.VERTICAL
			addView(head); addView(grid, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f))
		}
		top = FrameLayout(this).apply { setBackgroundColor(PANEL); addView(page) }
		setContentView(top)
		ViewCompat.setOnApplyWindowInsetsListener(top) { _, all ->
			val safe = all.getInsets(WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.displayCutout())
			val side = dp(if (resources.configuration.screenWidthDp < 500) 16 else 28)
			head.setPadding(safe.left + side, safe.top + dp(16), safe.right + side, dp(14))
			grid.setPadding(safe.left + side, dp(4), safe.right + side, safe.bottom + dp(24))
			all
		}
		columns()
		if (state == null || state.getBoolean("first", true)) first()
	}

	private var ready = false
	override fun onSaveInstanceState(out: Bundle) { super.onSaveInstanceState(out); out.putBoolean("first", !ready) }
	override fun onConfigurationChanged(now: Configuration) { super.onConfigurationChanged(now); columns() }
	private fun columns() {
		val wide = resources.configuration.screenWidthDp
		grid.numColumns = maxOf(2, (wide - (if (wide < 500) 32 else 56) + 14) / 244)
	}
	override fun onResume() { super.onResume(); look() } // you may have put a project there with the Files app

	// Go on with the project GoPad was told to open next, or show them all.
	private fun first() = busy("GoPad Engine", {
		Projects.unpack(this); Projects.sample(this)
		val next = Projects.next(this); val want = if (next.isFile) next.readText().trim() else ""
		next.delete()
		File(Projects.home(this), File(want).name).takeIf { want != "" && File(it, "project.godot").isFile && Projects.trouble(it) == null }
	}) { good, next -> ready = good; look(); if (!good) full("Couldn't get GoPad Engine ready") else if (next != null) open(next) }

	private fun look() { list = Projects.list(this); cards.notifyDataSetChanged() }

	private inner class Card : LinearLayout(this@StartActivity) {
		val picture = ImageView(context).apply { background = box(Color.parseColor("#1b2437")); clipToOutline = true }
		val name = words("", 17f, INK, true).apply { maxLines = 1; ellipsize = android.text.TextUtils.TruncateAt.END }
		val opened = words("", 14f, SUB).apply { maxLines = 1 }
		val more = words("•••", 14f, INK).apply { background = box(Color.parseColor("#e61b2437")); gravity = Gravity.CENTER; contentDescription = "More" }
		init {
			orientation = VERTICAL; background = box(FIELD); setPadding(dp(8), dp(8), dp(8), dp(10))
			addView(object : FrameLayout(context) { // as wide as the card, and two thirds as tall
				override fun onMeasure(w: Int, h: Int) = super.onMeasure(w, MeasureSpec.makeMeasureSpec(MeasureSpec.getSize(w) * 2 / 3, MeasureSpec.EXACTLY))
			}.apply {
				addView(picture, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
				addView(more, FrameLayout.LayoutParams(dp(48), dp(48), Gravity.TOP or Gravity.END).apply { setMargins(0, dp(6), dp(6), 0) })
			})
			addView(name.apply { setPadding(dp(6), dp(8), dp(6), 0) }); addView(opened.apply { setPadding(dp(6), 0, dp(6), 0) })
		}
	}

	private val cards = object : BaseAdapter() {
		override fun getCount() = 1 + Projects.TEMPLATES + list.size
		override fun getItem(i: Int) = i
		override fun getItemId(i: Int) = i.toLong()
		override fun getView(i: Int, old: View?, parent: ViewGroup): View = ((old as? Card) ?: Card()).apply {
			if (i == 0) {
				name.text = "New project"; opened.text = ""; more.visibility = View.GONE
				picture.setImageResource(R.drawable.plus); picture.scaleType = ImageView.ScaleType.CENTER
				setOnClickListener { make() }
				return@apply
			}
			if (i <= Projects.TEMPLATES) {
				val look = kindPicture(i - 1)
				name.text = Projects.KINDS[i - 1]; opened.text = "Template"; more.visibility = View.GONE
				if (look != null) picture.setImageBitmap(look) else picture.setImageResource(R.drawable.cube)
				picture.scaleType = if (look != null) ImageView.ScaleType.CENTER_CROP else ImageView.ScaleType.CENTER
				setOnClickListener { make(Projects.KINDS[i - 1]) }
				return@apply
			}
			val d = list[i - 1 - Projects.TEMPLATES]; val seen = picture(d)
			name.text = Projects.name(d); opened.text = Projects.daysAgo(context, d); more.visibility = View.VISIBLE
			if (seen != null) picture.setImageBitmap(seen) else picture.setImageResource(R.drawable.cube)
			picture.scaleType = if (seen != null) ImageView.ScaleType.CENTER_CROP else ImageView.ScaleType.CENTER
			setOnClickListener { tapped(d) }; more.setOnClickListener { menu(it, d) }
		}
	}

	private val looks = HashMap<Int, Bitmap>()
	private fun kindPicture(i: Int): Bitmap? = looks[i] ?: Projects.picture(this, i).takeIf { it.isFile }?.let { BitmapFactory.decodeFile(it.path) }?.also { looks[i] = it }
	private fun picture(d: File): Bitmap? {
		val f = File(d, ".godot/gopad.png"); val at = f.lastModified()
		if (pictures[d.path]?.first != at) pictures[d.path] = Pair(at, if (at > 0) BitmapFactory.decodeFile(f.path) else null)
		return pictures[d.path]?.second
	}

	private fun tapped(d: File) {
		val why = Projects.trouble(d)
		if (why != null) say("GoPad Engine can't open this project", why)
		else if (Projects.hasGoPad(d)) open(d)
		else dialog("Open " + Projects.name(d), "GoPad Engine adds its own folder, addons/gopad, to the project. One from an older Godot is also updated. A copy keeps the original as it is.")
			.setPositiveButton("Open a copy") { _, _ -> copy(d, Projects.name(d) + " copy") { open(it) } }
			.setNegativeButton("Open the original") { _, _ -> open(d) }.setNeutralButton("Cancel", null).show()
	}

	private val kinds = object : BaseAdapter() { // what a new project can start from, each with its picture
		override fun getCount() = Projects.KINDS.size
		override fun getItem(i: Int) = i
		override fun getItemId(i: Int) = i.toLong()
		override fun getView(i: Int, old: View?, parent: ViewGroup): View = LinearLayout(this@StartActivity).apply {
			gravity = Gravity.CENTER_VERTICAL; setPadding(dp(20), dp(6), dp(16), dp(6))
			val seen = kindPicture(i)
			addView(ImageView(context).apply {
				background = box(Color.parseColor("#1b2437")); clipToOutline = true
				if (seen != null) setImageBitmap(seen) else setImageResource(R.drawable.cube)
				scaleType = if (seen != null) ImageView.ScaleType.CENTER_CROP else ImageView.ScaleType.CENTER_INSIDE
			}, LinearLayout.LayoutParams(dp(114), dp(76)).apply { marginEnd = dp(14) })
			addView(LinearLayout(context).apply {
				orientation = LinearLayout.VERTICAL; addView(words(Projects.KINDS[i], 17f, INK, true)); addView(words(Projects.ABOUT[i], 14f, SUB))
			}, LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f))
		}
	}

	private fun make() {
		dialog("New project").setAdapter(kinds) { _, i -> make(Projects.KINDS[i]) }.setNegativeButton("Cancel", null).show()
	}
	private fun make(kind: String) = ask("Name your project", "", "Make project") { name ->
		busy("Making $name", { Projects.make(this, kind, name) }) { _, d -> if (d != null) open(d) else full("Couldn't make it") }
	}

	private fun menu(at: View, d: File) = PopupMenu(this, at).apply {
		for ((i, t) in listOf("Rename", "Make a copy", "Delete").withIndex()) menu.add(Menu.NONE, i, i, t)
		setOnMenuItemClickListener {
			when (it.itemId) {
				0 -> ask("Rename project", Projects.name(d), "Rename") { name -> Projects.rename(d, name); look() }
				1 -> ask("Copy project", Projects.name(d) + " copy", "Make a copy") { name -> copy(d, name) { } }
				2 -> dialog("Delete ${Projects.name(d)}?", "The whole project goes, with everything in it. You can't get it back.").setNegativeButton("Keep", null)
					.setPositiveButton("Delete") { _, _ -> busy("Deleting", { d.deleteRecursively() }) { _, good -> Projects.forget(this@StartActivity, d); look(); if (good != true) say("Couldn't delete all of it", "Try again.") } }.show()
			}
			true
		}
		show()
	}

	private fun copy(d: File, name: String, then: (File) -> Unit) =
		busy("Copying", { Projects.duplicate(this, d, name) }) { _, to -> look(); if (to != null) then(to) else full("Couldn't copy it") }

	// A project from somewhere else on this device: GoPad works on its own copy.
	private fun bring() {
		dialog("Bring a project in").setItems(arrayOf("A project ZIP", "A project's folder")) { _, i ->
			val zip = Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*") // some apps give a ZIP another type
			try {
				if (i == 0) startActivityForResult(zip, pickZip) else startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT_TREE), pick)
			} catch (e: android.content.ActivityNotFoundException) { say("Couldn't open the picker", "This device has no app to pick files with.") }
		}.setNegativeButton("Cancel", null).show()
	}
	override fun onActivityResult(asked: Int, how: Int, data: Intent?) {
		super.onActivityResult(asked, how, data)
		val link = data?.data
		if ((asked != pick && asked != pickZip) || how != RESULT_OK || link == null) return
		var why: String? = null
		busy(if (asked == pick) "Copying the project" else "Unpacking", { try { if (asked == pick) Projects.bring(this, link) else Projects.unzip(this, link) } catch (e: Projects.Refused) { why = e.message; null } }) { _, d ->
			look()
			if (d != null) open(d) else if (why != null) say("GoPad Engine can't open this project", why!!) else full("Couldn't copy it")
		}
	}

	private fun open(d: File) {
		if (opening) return
		opening = true
		val over = cover(Projects.name(d))
		thread {
			val good = try { Projects.prepare(this, d) } catch (e: Exception) { false }
			runOnUiThread {
				if (isDestroyed) return@runOnUiThread
				if (!good) { opening = false; top.removeView(over); full("Couldn't open it"); return@runOnUiThread }
				Projects.opened(this, d)
				startActivity(EditorActivity.open(this, d))
				@Suppress("DEPRECATION") overridePendingTransition(0, 0)
				finish()
			}
		}
	}

	private fun cover(title: String) = Loading(this, title).also { top.addView(it) }
	private fun <T> busy(title: String, work: () -> T?, then: (Boolean, T?) -> Unit) {
		val over = cover(title)
		thread {
			var good = true
			val out = try { work() } catch (e: Exception) { android.util.Log.e("GoPad", title, e); good = false; null }
			runOnUiThread { if (!isDestroyed) { top.removeView(over); then(good, out) } }
		}
	}
	private fun dialog(title: String, more: String? = null) = AlertDialog.Builder(this, android.R.style.Theme_DeviceDefault_Dialog_Alert).setTitle(title).apply { if (more != null) setMessage(more) }
	private fun say(title: String, more: String) { dialog(title, more).setPositiveButton("OK", null).show() }
	private fun full(title: String) = say(title, "There may not be enough room left on this device.")
	private fun ask(title: String, text: String, go: String, then: (String) -> Unit) {
		val field = EditText(this).apply { setText(text); hint = "My game"; setSingleLine(); inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_CAP_SENTENCES; setSelection(text.length) }
		val around = FrameLayout(this).apply { setPadding(dp(20), dp(8), dp(20), 0); addView(field) }
		val done = { then(field.text.toString().trim().ifEmpty { "My game" }) }
		val box = dialog(title).setView(around).setNegativeButton("Cancel", null).setPositiveButton(go) { _, _ -> done() }.create()
		field.setOnEditorActionListener { _, _, _ -> box.dismiss(); done(); true }
		@Suppress("DEPRECATION") box.window?.setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_STATE_VISIBLE or WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE)
		box.show(); field.requestFocus()
	}
}
