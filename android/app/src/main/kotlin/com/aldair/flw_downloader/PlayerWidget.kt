package com.aldair.flw_downloader

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.view.KeyEvent
import android.widget.RemoteViews

/** Mini leitor para o ecrã inicial do telemóvel. */
class PlayerWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        manager.updateAppWidget(ids, views(context))
    }

    companion object {
        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, PlayerWidget::class.java))
            if (ids.isNotEmpty()) manager.updateAppWidget(ids, views(context))
        }

        private fun views(context: Context): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.player_widget)
            views.setTextViewText(R.id.widget_title, PlayerState.title ?: "Nada a tocar")
            views.setImageViewResource(
                R.id.widget_play,
                if (PlayerState.playing) android.R.drawable.ic_media_pause else android.R.drawable.ic_media_play,
            )
            val link = if (PlayerState.title != null) "flwdownloader://player" else "flwdownloader://downloads"
            views.setOnClickPendingIntent(
                R.id.widget_root,
                PendingIntent.getActivity(
                    context, 0, PlayerState.openIntent(context, link),
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                ),
            )
            listOf(
                R.id.widget_previous to KeyEvent.KEYCODE_MEDIA_PREVIOUS,
                R.id.widget_play to KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE,
                R.id.widget_next to KeyEvent.KEYCODE_MEDIA_NEXT,
            ).forEach { (id, key) ->
                views.setOnClickPendingIntent(id, PlayerState.buttonPendingIntent(context, key))
            }
            return views
        }
    }
}
