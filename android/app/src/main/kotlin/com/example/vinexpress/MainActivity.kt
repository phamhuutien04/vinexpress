package com.example.vinexpress

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL_NAME = "com.vinexpress.app/system_notifications"
        private const val NOTIFICATION_CHANNEL_ID = "vinexpress_status_alerts_v2"
        private const val NOTIFICATION_CHANNEL_TITLE = "Thông báo đơn hàng & ví VinExpress"
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        allowScreenshotsAndRecording()
    }

    override fun onResume() {
        super.onResume()
        allowScreenshotsAndRecording()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) {
            allowScreenshotsAndRecording()
        }
    }

    private fun allowScreenshotsAndRecording() {
        window?.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        ensureNotificationChannel()

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL_NAME)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "showNotification" -> {
                        val id = call.argument<Int>("id")
                            ?: (System.currentTimeMillis() % Int.MAX_VALUE).toInt()
                        val title = call.argument<String>("title") ?: "VinExpress"
                        val body = call.argument<String>("body") ?: ""
                        val subText = call.argument<String>("subText")
                        val delayMs = call.argument<Int>("delayMs") ?: 0

                        if (delayMs > 0) {
                            Handler(Looper.getMainLooper()).postDelayed({
                                postSystemNotification(id, title, body, subText)
                            }, delayMs.toLong())
                        } else {
                            postSystemNotification(id, title, body, subText)
                        }
                        result.success(true)
                    }
                    "areNotificationsEnabled" -> {
                        val manager = applicationContext.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                        val enabled = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                            manager.areNotificationsEnabled()
                        } else {
                            true
                        }
                        result.success(enabled)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun ensureNotificationChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = applicationContext.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val soundUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
        val audioAttributes = AudioAttributes.Builder()
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .setUsage(AudioAttributes.USAGE_NOTIFICATION)
            .build()

        val channel = NotificationChannel(
            NOTIFICATION_CHANNEL_ID,
            NOTIFICATION_CHANNEL_TITLE,
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "Hiển thị thông báo trạng thái đơn hàng, giao nhận và biến động ví trên thanh trạng thái"
            enableLights(true)
            lightColor = 0xFF00796B.toInt()
            enableVibration(true)
            vibrationPattern = longArrayOf(0, 240, 120, 240)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            setSound(soundUri, audioAttributes)
        }
        manager.createNotificationChannel(channel)
    }

    @Suppress("DEPRECATION")
    private fun postSystemNotification(
        id: Int,
        title: String,
        body: String,
        subText: String?
    ) {
        ensureNotificationChannel()
        val appCtx = applicationContext
        val manager = appCtx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        val launchIntent = Intent(appCtx, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val pendingFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        val pendingIntent = PendingIntent.getActivity(appCtx, id, launchIntent, pendingFlags)

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(appCtx, NOTIFICATION_CHANNEL_ID)
        } else {
            Notification.Builder(appCtx)
                .setPriority(Notification.PRIORITY_HIGH)
                .setDefaults(Notification.DEFAULT_ALL)
        }

        builder
            .setSmallIcon(appCtx.applicationInfo.icon)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(Notification.BigTextStyle().bigText(body))
            .setAutoCancel(true)
            .setShowWhen(true)
            .setWhen(System.currentTimeMillis())
            .setContentIntent(pendingIntent)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
            builder.setColor(0xFF00796B.toInt())
            builder.setCategory(Notification.CATEGORY_STATUS)
            builder.setVisibility(Notification.VISIBILITY_PUBLIC)
        }
        if (!subText.isNullOrBlank()) {
            builder.setSubText(subText)
        }

        manager.notify(id, builder.build())
    }
}
