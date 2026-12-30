package app.deadlineradar.deadline_radar

import android.app.Activity
import android.content.Context
import android.content.res.ColorStateList
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.RippleDrawable
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

/** What rings, over the lock screen, with a way to stop it. */
class RingActivity : Activity() {
    private lateinit var title: TextView
    private lateinit var body: TextView
    private lateinit var again: Button

    @Suppress("DEPRECATION")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON,
            )
        }
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        val words = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
        }
        title = text(34f, Color.WHITE, Typeface.BOLD).also(words::addView)
        body = text(20f, MINT, Typeface.NORMAL).also(words::addView)
        val page = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(24), dp(24), dp(24), dp(24))
            addView(
                ScrollView(context).apply {
                    isFillViewport = true
                    addView(words)
                },
                LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, 0, 1f),
            )
            addView(button("Stop", CORAL, INK, 76, RingService.STOP))
            again = button("Again in 10 minutes", PINE, Color.WHITE, 60, RingService.AGAIN)
            addView(again)
        }
        setContentView(
            FrameLayout(this).apply {
                setBackgroundColor(INK)
                addView(Rings(context))
                addView(page)
                setOnApplyWindowInsetsListener { _, insets ->
                    page.setPadding(
                        dp(24) + insets.systemWindowInsetLeft, dp(24) + insets.systemWindowInsetTop,
                        dp(24) + insets.systemWindowInsetRight, dp(24) + insets.systemWindowInsetBottom,
                    )
                    insets
                }
            },
        )
        show()
        RingService.onChanged = ::show
    }

    private fun show() {
        val ringing = RingService.ringing
        if (ringing.isEmpty()) return finish()
        title.text = ringing.joinToString("\n") { it.title }
        body.text = ringing.map { it.body }.distinct().joinToString("\n")
        again.visibility = if (ringing.any { it.round > 0 }) View.VISIBLE else View.GONE
    }

    override fun onDestroy() {
        RingService.onChanged = null
        super.onDestroy()
    }

    private fun text(size: Float, ink: Int, style: Int) = TextView(this).apply {
        textSize = size
        setTextColor(ink)
        setTypeface(typeface, style)
        gravity = Gravity.CENTER
        setPadding(0, dp(8), 0, dp(8))
    }

    private fun button(text: String, paper: Int, ink: Int, height: Int, action: String) = Button(this).apply {
        this.text = text
        isAllCaps = false
        textSize = 20f
        setTextColor(ink)
        setTypeface(typeface, Typeface.BOLD)
        stateListAnimator = null
        minHeight = dp(height)
        background = RippleDrawable(
            ColorStateList.valueOf(0x33FFFFFF),
            GradientDrawable().apply {
                setColor(paper)
                cornerRadius = dp(24).toFloat()
            },
            null,
        )
        layoutParams = LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT)
            .apply { topMargin = dp(12) }
        setOnClickListener { RingService.tell(this@RingActivity, action) }
    }

    private fun dp(size: Int) = (size * resources.displayMetrics.density).toInt()

    /** The rings of the radar, as on the first page of the app. */
    private class Rings(context: Context) : View(context) {
        private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = PINE }

        override fun onDraw(canvas: Canvas) {
            for ((i, part) in listOf(0.62f, 0.44f, 0.26f).withIndex()) {
                paint.alpha = 90 + i * 50
                canvas.drawCircle(width / 2f, height * 0.36f, width * part, paint)
            }
        }
    }

    private companion object {
        val INK = Color.parseColor("#0B2621")
        val PINE = Color.parseColor("#17594C")
        val MINT = Color.parseColor("#A6E3C7")
        val CORAL = Color.parseColor("#FF6848")
    }
}
