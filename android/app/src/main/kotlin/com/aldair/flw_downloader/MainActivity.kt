package com.aldair.flw_downloader

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.PictureInPictureParams
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.util.Rational
import android.view.WindowManager
import com.ryanheise.audioservice.AudioService
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    private var channel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "flw/platform").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "updatePlayer" -> {
                        PlayerState.update(
                            applicationContext,
                            call.argument<String>("title"),
                            call.argument<Boolean>("playing") == true,
                        )
                        result.success(null)
                    }
                    "overlayState" -> result.success(
                        mapOf(
                            "supported" to (Build.VERSION.SDK_INT >= 26),
                            "allowed" to Settings.canDrawOverlays(this@MainActivity),
                            "enabled" to PlayerState.overlayEnabled(applicationContext),
                        ),
                    )
                    "setOverlay" -> {
                        PlayerState.setOverlayEnabled(applicationContext, call.arguments == true)
                        result.success(null)
                    }
                    "openOverlaySettings" -> {
                        startActivity(
                            Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName")),
                        )
                        result.success(null)
                    }
                    "keepScreenOn" -> {
                        val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                        if (call.arguments == true) window.addFlags(flag) else window.clearFlags(flag)
                        result.success(null)
                    }
                    "enterPip" -> result.success(
                        enterPip(call.argument<Int>("width") ?: 16, call.argument<Int>("height") ?: 9),
                    )
                    "pinWidget" -> {
                        val manager = AppWidgetManager.getInstance(this@MainActivity)
                        result.success(
                            Build.VERSION.SDK_INT >= 26 && manager.isRequestPinAppWidgetSupported &&
                                manager.requestPinAppWidget(
                                    ComponentName(this@MainActivity, PlayerWidget::class.java), null, null,
                                ),
                        )
                    }
                    "requestNotifications" -> {
                        if (Build.VERSION.SDK_INT >= 33 &&
                            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
                        ) {
                            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 71)
                        }
                        result.success(null)
                    }
                    "deviceInfo" -> result.success(
                        mapOf(
                            "model" to listOf(Build.MANUFACTURER.replaceFirstChar { it.uppercase() }, Build.MODEL)
                                .joinToString(" "),
                            "abis" to Build.SUPPORTED_ABIS.toList(),
                        ),
                    )
                    "openNotificationSettings" -> {
                        if (Build.VERSION.SDK_INT >= 26) {
                            startActivity(
                                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                    .putExtra(Settings.EXTRA_APP_PACKAGE, packageName),
                            )
                        }
                        result.success(Build.VERSION.SDK_INT >= 26)
                    }
                    "notify" -> {
                        notify(
                            call.argument<Int>("id") ?: 0,
                            call.argument<String>("title") ?: "",
                            call.argument<String>("text") ?: "",
                            call.argument<String>("link") ?: "",
                        )
                        result.success(null)
                    }
                    "initialLink" -> {
                        // Reaberta a partir dos recentes, a intenção antiga não conta.
                        val old = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
                        result.success(if (old) null else linkOf(intent))
                        intent.data = null
                        if (intent.action == AudioService.NOTIFICATION_CLICK_ACTION) intent.action = Intent.ACTION_MAIN
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    private fun linkOf(intent: Intent): String? = when {
        intent.action == AudioService.NOTIFICATION_CLICK_ACTION -> "flwdownloader://player"
        intent.data?.scheme == "flwdownloader" -> intent.data.toString()
        else -> null
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        linkOf(intent)?.let { channel?.invokeMethod("link", it) }
    }

    override fun onStart() {
        super.onStart()
        PlayerState.setAppVisible(applicationContext, true)
    }

    override fun onStop() {
        PlayerState.setAppVisible(applicationContext, false)
        super.onStop()
    }

    private fun enterPip(width: Int, height: Int): Boolean {
        if (Build.VERSION.SDK_INT < 26 || !packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)) {
            return false
        }
        // O Android só aceita proporções entre 1:2,39 e 2,39:1.
        val ratio = (width.toFloat() / height.coerceAtLeast(1)).coerceIn(0.42f, 2.39f)
        return enterPictureInPictureMode(
            PictureInPictureParams.Builder().setAspectRatio(Rational((ratio * 1000).toInt(), 1000)).build(),
        )
    }

    override fun onPictureInPictureModeChanged(isInPictureInPictureMode: Boolean, newConfig: Configuration) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        channel?.invokeMethod("pip", isInPictureInPictureMode)
    }

    private fun notify(id: Int, title: String, text: String, link: String) {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(
                NotificationChannel("downloads", "Downloads", NotificationManager.IMPORTANCE_DEFAULT),
            )
        }
        val open = PendingIntent.getActivity(
            this, id, PlayerState.openIntent(this, link),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        @Suppress("DEPRECATION")
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            android.app.Notification.Builder(this, "downloads")
        } else {
            android.app.Notification.Builder(this)
        }
        manager.notify(
            id,
            builder.setSmallIcon(android.R.drawable.stat_sys_download_done)
                .setContentTitle(title).setContentText(text)
                .setContentIntent(open).setAutoCancel(true).build(),
        )
    }
}
