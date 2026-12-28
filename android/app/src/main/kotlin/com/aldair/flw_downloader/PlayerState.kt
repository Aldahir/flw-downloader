package com.aldair.flw_downloader

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.view.KeyEvent
import com.ryanheise.audioservice.MediaButtonReceiver

/** O que está a tocar, partilhado pelo widget e pelo leitor flutuante. */
object PlayerState {
    var title: String? = null
        private set
    var playing = false
        private set
    private var appVisible = true

    fun update(context: Context, newTitle: String?, isPlaying: Boolean) {
        title = newTitle
        playing = isPlaying
        PlayerWidget.refresh(context)
        syncOverlay(context)
    }

    fun setAppVisible(context: Context, visible: Boolean) {
        appVisible = visible
        syncOverlay(context)
    }

    private fun prefs(context: Context) = context.getSharedPreferences("flw_native", Context.MODE_PRIVATE)

    fun overlayEnabled(context: Context) = prefs(context).getBoolean("overlay", false)

    fun setOverlayEnabled(context: Context, enabled: Boolean) {
        prefs(context).edit().putBoolean("overlay", enabled).apply()
        syncOverlay(context)
    }

    private fun syncOverlay(context: Context) {
        if (!appVisible && title != null && overlayEnabled(context)) {
            FloatingPlayer.show(context)
        } else {
            FloatingPlayer.hide()
        }
    }

    fun openIntent(context: Context, link: String): Intent =
        Intent(Intent.ACTION_VIEW, Uri.parse(link), context, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)

    private fun buttonIntent(context: Context, key: Int): Intent =
        Intent(Intent.ACTION_MEDIA_BUTTON)
            .setClass(context, MediaButtonReceiver::class.java)
            .putExtra(Intent.EXTRA_KEY_EVENT, KeyEvent(KeyEvent.ACTION_DOWN, key))

    fun press(context: Context, key: Int) = context.sendBroadcast(buttonIntent(context, key))

    fun buttonPendingIntent(context: Context, key: Int): PendingIntent =
        PendingIntent.getBroadcast(
            context, key, buttonIntent(context, key),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
}
