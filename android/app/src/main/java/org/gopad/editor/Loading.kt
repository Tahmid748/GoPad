package org.gopad.editor

import android.annotation.SuppressLint
import android.content.Context
import android.content.res.ColorStateList
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.view.Gravity
import android.view.View
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView

val PANEL = Color.parseColor("#222226")
val FIELD = Color.parseColor("#303036")
val INK = Color.parseColor("#f4f3f1")
val SUB = Color.parseColor("#adabb1")
val ACCENT = Color.parseColor("#ff6f52")

fun Context.dp(x: Number) = (x.toFloat() * resources.displayMetrics.density + .5f).toInt()
fun Context.words(text: String, size: Float, color: Int, bold: Boolean = false) = TextView(this).apply {
	this.text = text; textSize = size; setTextColor(color)
	if (bold) typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
}
fun Context.box(color: Int, round: Int) = GradientDrawable().apply { setColor(color); cornerRadius = dp(round).toFloat() }

/** What you see while something slow happens. The ring turns by itself, also while Godot is busy. */
@SuppressLint("ViewConstructor")
class Loading(c: Context, title: String) : FrameLayout(c) {
	private val ring = ProgressBar(c).apply { indeterminateTintList = ColorStateList.valueOf(ACCENT) }
	private val bar = ProgressBar(c, null, android.R.attr.progressBarStyleHorizontal).apply {
		max = 1000; progressTintList = ColorStateList.valueOf(ACCENT); visibility = View.GONE
	}
	private val note = c.words("", 15f, SUB).apply { gravity = Gravity.CENTER }

	init {
		setBackgroundColor(PANEL)
		isClickable = true
		val icon = ImageView(c).apply {
			setImageResource(R.drawable.icon_front); background = c.box(c.getColor(R.color.icon_back), 22); clipToOutline = true
		}
		val middle = FrameLayout(c).apply {
			addView(ring, LayoutParams(c.dp(40), c.dp(40), Gravity.CENTER))
			addView(bar, LayoutParams(c.dp(260), c.dp(12), Gravity.CENTER))
		}
		addView(LinearLayout(c).apply {
			orientation = LinearLayout.VERTICAL; gravity = Gravity.CENTER_HORIZONTAL
			addView(icon, LinearLayout.LayoutParams(c.dp(96), c.dp(96)))
			addView(c.words(title, 24f, INK, true).apply { gravity = Gravity.CENTER; setPadding(c.dp(24), c.dp(18), c.dp(24), c.dp(10)) })
			addView(middle, LinearLayout.LayoutParams(c.dp(260), c.dp(48)))
			addView(note, LinearLayout.LayoutParams(LayoutParams.MATCH_PARENT, c.dp(44)))
		}, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT, Gravity.CENTER))
	}

	/** 0 to 1; below 0 is not known. */
	fun to(part: Float, small: String) {
		bar.visibility = if (part >= 0) View.VISIBLE else View.GONE
		ring.visibility = if (part >= 0) View.GONE else View.VISIBLE
		bar.progress = (part * 1000).toInt()
		if (note.text != small) note.text = small
	}
}
