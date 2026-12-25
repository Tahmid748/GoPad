package org.gopad.editor

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.SystemClock
import android.view.Gravity
import android.view.View
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import kotlin.math.cos
import kotlin.math.sin

val PANEL = Color.parseColor("#151d2e")
val FIELD = Color.parseColor("#232d42")
val INK = Color.parseColor("#e4e4ea")
val SUB = Color.parseColor("#9ba4b7")
val ACCENT = Color.parseColor("#b4adcb")

fun Context.dp(x: Number) = (x.toFloat() * resources.displayMetrics.density + .5f).toInt()
fun Context.words(text: String, size: Float, color: Int, bold: Boolean = false) = TextView(this).apply {
	this.text = text; textSize = size; setTextColor(color)
	if (bold) typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL)
}
val EDGE = Color.parseColor("#3e4960")
/** Cut like a block, with a thin line around it, as everything in GoPad Engine. */
fun Context.box(color: Int) = GradientDrawable().apply { setColor(color); cornerRadius = dp(3).toFloat(); setStroke(dp(1), EDGE) }

/** The logo's cubes in a row: lines at first, solid as far as it is. Not known (below 0): they take turns. loading_screen.gd draws the same. */
class Cubes(c: Context) : View(c) {
	var part = -1f
		set(v) { field = v; invalidate() }
	private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { strokeWidth = c.dp(1.5f).toFloat() }
	private val path = Path()
	private val sides = listOf(intArrayOf(3, 4, 5, 6) to Color.parseColor("#cfcbde"), intArrayOf(3, 6, 1, 2) to Color.parseColor("#7b7598"), intArrayOf(6, 5, 0, 1) to Color.parseColor("#9c95b8"))
	override fun onDraw(canvas: Canvas) {
		val n = 9; val r = context.dp(12).toFloat(); val step = (width - 2 * r) / (n - 1); val now = (SystemClock.uptimeMillis() % 1257) / 1257f * 2 * Math.PI
		for (i in 0 until n) {
			val solid = (if (part >= 0) part * n - i else 1.6f * cos(now - i * .7).toFloat()).coerceIn(0f, 1f)
			val xs = FloatArray(7) { r + step * i + if (it < 6) r * cos(Math.PI / 6 + it * Math.PI / 3).toFloat() else 0f }
			val ys = FloatArray(7) { height / 2f + if (it < 6) r * sin(Math.PI / 6 + it * Math.PI / 3).toFloat() else 0f }
			for ((at, color) in sides) {
				path.rewind(); at.forEachIndexed { k, p -> if (k == 0) path.moveTo(xs[p], ys[p]) else path.lineTo(xs[p], ys[p]) }; path.close()
				paint.style = Paint.Style.STROKE; paint.color = EDGE; canvas.drawPath(path, paint)
				paint.style = Paint.Style.FILL; paint.color = color; paint.alpha = (solid * 255).toInt(); canvas.drawPath(path, paint)
			}
		}
		if (part < 0) postInvalidateOnAnimation()
	}
}

/** What you see while something slow happens. */
@SuppressLint("ViewConstructor")
class Loading(c: Context, title: String) : FrameLayout(c) {
	private val cubes = Cubes(c)
	private val note = c.words("", 15f, SUB).apply { gravity = Gravity.CENTER }

	init {
		setBackgroundColor(PANEL)
		isClickable = true
		val icon = ImageView(c).apply {
			setImageResource(R.drawable.logo)
		}
		addView(LinearLayout(c).apply {
			orientation = LinearLayout.VERTICAL; gravity = Gravity.CENTER_HORIZONTAL
			addView(icon, LinearLayout.LayoutParams(c.dp(96), c.dp(96)))
			addView(c.words(title, 24f, INK, true).apply { gravity = Gravity.CENTER; setPadding(c.dp(24), c.dp(18), c.dp(24), c.dp(10)) })
			addView(cubes, LinearLayout.LayoutParams(c.dp(260), c.dp(48)))
			addView(note, LinearLayout.LayoutParams(LayoutParams.MATCH_PARENT, c.dp(44)))
		}, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT, Gravity.CENTER))
	}

	/** 0 to 1; below 0 is not known. */
	fun to(part: Float, small: String) {
		cubes.part = part
		if (note.text != small) note.text = small
	}
}
