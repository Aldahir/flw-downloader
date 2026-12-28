package com.aldair.flw_downloader

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.provider.Settings
import android.text.TextUtils
import android.view.Gravity
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.ImageButton
import android.widget.LinearLayout
import android.widget.TextView

/** Leitor pequeno, arrastável, por cima das outras aplicações (precisa de autorização). */
@SuppressLint("StaticFieldLeak") // vive com o contexto da aplicação
object FloatingPlayer {
    private var view: View? = null
    private var titleView: TextView? = null
    private var playButton: ImageButton? = null

    fun show(context: Context) {
        if (Build.VERSION.SDK_INT < 26 || !Settings.canDrawOverlays(context)) return
        if (view == null) create(context.applicationContext)
        titleView?.text = PlayerState.title
        playButton?.setImageResource(
            if (PlayerState.playing) android.R.drawable.ic_media_pause else android.R.drawable.ic_media_play,
        )
    }

    fun hide() {
        val current = view ?: return
        (current.context.getSystemService(Context.WINDOW_SERVICE) as WindowManager).removeView(current)
        view = null
    }

    @SuppressLint("ClickableViewAccessibility", "NewApi")
    private fun create(context: Context) {
        val windows = context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
        val density = context.resources.displayMetrics.density
        fun dp(value: Int) = (value * density).toInt()

        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = dp(16)
            y = dp(120)
        }

        val root = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(12), dp(8), dp(12), dp(4))
            background = GradientDrawable().apply {
                setColor(Color.parseColor("#F22A2E37"))
                cornerRadius = dp(16).toFloat()
            }
        }
        titleView = TextView(context).apply {
            setTextColor(Color.WHITE)
            textSize = 13f
            maxLines = 1
            ellipsize = TextUtils.TruncateAt.END
            width = dp(200)
        }
        root.addView(titleView)

        val row = LinearLayout(context).apply { gravity = Gravity.CENTER }
        fun button(icon: Int, label: String, action: () -> Unit) = ImageButton(context).apply {
            setImageResource(icon)
            contentDescription = label
            setBackgroundColor(Color.TRANSPARENT)
            setColorFilter(Color.WHITE)
            setOnClickListener { action() }
            row.addView(this, LinearLayout.LayoutParams(dp(48), dp(44)))
        }
        button(android.R.drawable.ic_media_previous, "Anterior") {
            PlayerState.press(context, KeyEvent.KEYCODE_MEDIA_PREVIOUS)
        }
        playButton = button(android.R.drawable.ic_media_play, "Tocar ou pausar") {
            PlayerState.press(context, KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE)
        }
        button(android.R.drawable.ic_media_next, "Seguinte") {
            PlayerState.press(context, KeyEvent.KEYCODE_MEDIA_NEXT)
        }
        button(android.R.drawable.ic_menu_close_clear_cancel, "Fechar") {
            PlayerState.press(context, KeyEvent.KEYCODE_MEDIA_PAUSE)
            hide()
        }
        root.addView(row)

        // Arrastar move a janela; um toque abre o leitor.
        var startX = 0
        var startY = 0
        var downX = 0f
        var downY = 0f
        var moved = false
        root.setOnTouchListener { _, event ->
            when (event.action) {
                MotionEvent.ACTION_DOWN -> {
                    startX = params.x
                    startY = params.y
                    downX = event.rawX
                    downY = event.rawY
                    moved = false
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = event.rawX - downX
                    val dy = event.rawY - downY
                    if (moved || dx * dx + dy * dy > dp(8) * dp(8)) {
                        moved = true
                        params.x = startX + dx.toInt()
                        params.y = startY + dy.toInt()
                        windows.updateViewLayout(root, params)
                    }
                }
                MotionEvent.ACTION_UP -> if (!moved) {
                    context.startActivity(PlayerState.openIntent(context, "flwdownloader://player"))
                }
            }
            true
        }

        windows.addView(root, params)
        view = root
    }
}
