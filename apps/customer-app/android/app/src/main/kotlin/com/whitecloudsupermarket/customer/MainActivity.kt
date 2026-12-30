package com.whitecloudsupermarket.customer

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.media.AudioAttributes
import android.media.RingtoneManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelId = "white_cloud_updates_v1"
    private val bridgeName = "white_cloud/phone_alerts"
    private val tapExtra = "white_cloud_local_alert"
    private var bridge: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createChannel()
    }

    private fun createChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(channelId, "White Cloud updates", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "Order and work updates"
                enableVibration(true)
                vibrationPattern = longArrayOf(0, 250, 150, 250)
                lockscreenVisibility = Notification.VISIBILITY_PRIVATE
                setSound(RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION),
                    AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_NOTIFICATION).build())
            }
            getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "white_cloud/product").setMethodCallHandler { call, result ->
            val text = call.arguments as? String
            if (call.method != "share" || text.isNullOrBlank()) {
                result.notImplemented()
            } else {
                val send = Intent(Intent.ACTION_SEND).apply {
                    type = "text/plain"
                    putExtra(Intent.EXTRA_TEXT, text)
                }
                try {
                    startActivity(Intent.createChooser(send, null))
                    result.success(null)
                } catch (e: android.content.ActivityNotFoundException) {
                    result.error("UNAVAILABLE", null, null)
                }
            }
        }
        createChannel()
        bridge = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, bridgeName)
        bridge?.setMethodCallHandler { call, result ->
            when (call.method) {
                "show" -> {
                    val id = call.argument<String>("id")
                    if (id.isNullOrBlank()) result.error("INVALID_NOTICE", "Missing notice id", null)
                    else result.success(showAlert(id, call.argument("title"), call.argument("body")))
                }
                "consumeTap" -> {
                    val tapped = intent?.getBooleanExtra(tapExtra, false) == true
                    intent?.removeExtra(tapExtra)
                    result.success(tapped)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (intent.getBooleanExtra(tapExtra, false)) {
            bridge?.invokeMethod("alertTapped", null)
        }
    }

    private fun showAlert(id: String, title: String?, body: String?): Boolean {
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return false
        val manager = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 24 && !manager.areNotificationsEnabled()) return false
        val target = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(tapExtra, true)
        }
        val pending = PendingIntent.getActivity(this, id.hashCode(), target,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this, channelId)
            else Notification.Builder(this).setPriority(Notification.PRIORITY_HIGH)
                .setDefaults(Notification.DEFAULT_SOUND or Notification.DEFAULT_VIBRATE)
        val text = body?.takeIf { it.isNotBlank() } ?: "Open the app to see your update."
        builder.setSmallIcon(android.R.drawable.ic_dialog_info)
            .setContentTitle(title?.takeIf { it.isNotBlank() } ?: "White Cloud")
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setVisibility(Notification.VISIBILITY_PRIVATE)
            .setContentIntent(pending)
            .setAutoCancel(true)
        manager.notify(id, 0, builder.build())
        return true
    }
}
