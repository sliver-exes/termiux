package com.sliverexes.termiux

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder

// Foreground service that keeps the process alive while SSH sessions are
// open. Started and stopped through the `termiux/session_service` channel.
class SessionService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // Every start through startForegroundService must reach
        // startForeground, or Android kills the app after ~5 s. So even a
        // stop request (ACTION_STOP) or a null intent (restart after process
        // death: the SSH sessions died with the process) posts the
        // notification first and only then stops the service.
        val stopping = intent == null || intent.action == ACTION_STOP
        val count = intent?.getIntExtra("count", 1) ?: 1
        val nm = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL, "Open sessions", NotificationManager.IMPORTANCE_LOW)
            )
        }
        val text = if (count == 1) "1 session open" else "$count sessions open"
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL)
        } else {
            @Suppress("DEPRECATION") Notification.Builder(this)
        }
        val notification = builder
            .setContentTitle("Termiux")
            .setContentText(text)
            .setSmallIcon(R.drawable.ic_stat_session)
            .setContentIntent(activityIntent(ACTION_OPEN_CONNECTIONS, 1))
            .addAction(
                Notification.Action.Builder(
                    null,
                    "Disconnect all",
                    activityIntent(ACTION_DISCONNECT_ALL, 2)
                ).build()
            )
            .setOngoing(true)
            .build()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        } else {
            startForeground(ID, notification)
        }
        if (stopping) {
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
        }
        return START_NOT_STICKY
    }

    // Android 15 caps dataSync foreground services; stop cleanly when the
    // system calls this, otherwise it crashes the app. Dart is told so it can
    // start the service again while the app is in the foreground.
    override fun onTimeout(startId: Int, fgsType: Int) {
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
        timeoutListener?.invoke()
    }

    // Brings MainActivity forward (singleTop -> onNewIntent) with an action
    // extra that MainActivity forwards to Dart.
    private fun activityIntent(action: String, code: Int): PendingIntent {
        val intent = Intent(this, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            .putExtra(EXTRA_ACTION, action)
        return PendingIntent.getActivity(
            this, code, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    companion object {
        const val EXTRA_ACTION = "termiux_action"
        const val ACTION_STOP = "com.sliverexes.termiux.STOP_SESSION_SERVICE"
        const val ACTION_OPEN_CONNECTIONS = "openConnections"
        const val ACTION_DISCONNECT_ALL = "disconnectAll"
        const val CHANNEL = "termiux_sessions"
        const val ID = 4201

        // Set by MainActivity while it is alive; called on the main thread.
        @Volatile
        var timeoutListener: (() -> Unit)? = null
    }
}
