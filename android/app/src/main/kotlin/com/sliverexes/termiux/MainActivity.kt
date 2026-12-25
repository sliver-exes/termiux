package com.sliverexes.termiux

import android.content.ComponentName
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// Channel layout (see ARCHITECTURE.md):
//   termiux/privacy        setSecure(secure: bool)   FLAG_SECURE toggle;
//                          setKeepScreenOn(on: bool) FLAG_KEEP_SCREEN_ON toggle
//   termiux/dynamic_color  getCorePalette()          Material You palette
//   termiux/native         nativeLibraryDir()        path of librclone.so dir
//   termiux/session_service start(count) / stop()    foreground service;
//                          getInitialAction() -> cold-start notification action (once)
//                          native -> Dart notificationAction(openConnections|disconnectAll),
//                          serviceTimedOut (Android 15 dataSync cap reached)
//   termiux/network        native -> Dart defaultNetworkChanged (NetworkWatcher)
//   termiux/app_icon       get() / set(icon: 1|2)     launcher activity-alias switch
//   termiux/downloads      publish(path, name[, subdir]) temp file -> Downloads/Termiux[/subdir]
//                          list/delete/read           this app's own files (backups)
// Privacy and dynamic_color are adapted from PVE Manager (MIT, Canary233).
class MainActivity : FlutterFragmentActivity() {
    private val publisher by lazy { DownloadsPublisher(applicationContext) }
    private var sessionChannel: MethodChannel? = null
    private var networkWatcher: NetworkWatcher? = null
    private var pendingLegacyWrite: ((Boolean) -> Unit)? = null
    private var pendingLegacyResult: MethodChannel.Result? = null
    // Notification action the activity was cold-started with; Dart fetches it
    // through getInitialAction once its handler is ready.
    private var launchAction: String? = null
    private var notificationAsked = false

    // Ask for the panel's top refresh rate at the current resolution (120 Hz
    // on the S23 Ultra) instead of the system's adaptive default.
    // Same approach as PVE Manager d7b969f.
    private fun requestHighRefreshRate() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return
        val display = display ?: return
        val current = display.mode
        val best = display.supportedModes
            .filter {
                it.physicalWidth == current.physicalWidth &&
                    it.physicalHeight == current.physicalHeight
            }
            .maxByOrNull { it.refreshRate } ?: return
        val attrs = window.attributes
        if (attrs.preferredDisplayModeId != best.modeId) {
            attrs.preferredDisplayModeId = best.modeId
            window.attributes = attrs
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        requestHighRefreshRate()
        launchAction = intent?.getStringExtra(SessionService.EXTRA_ACTION)
        intent?.removeExtra(SessionService.EXTRA_ACTION)
    }

    override fun onDestroy() {
        SessionService.timeoutListener = null
        // A permission dialog that outlives the activity would leave the Dart
        // await hanging forever.
        failPendingLegacyWrite()
        networkWatcher?.stop()
        networkWatcher = null
        super.onDestroy()
    }

    override fun onResume() {
        super.onResume()
        requestHighRefreshRate()
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_LEGACY_WRITE) {
            val cb = pendingLegacyWrite
            pendingLegacyWrite = null
            pendingLegacyResult = null
            cb?.invoke(
                grantResults.isNotEmpty() &&
                    grantResults[0] == android.content.pm.PackageManager.PERMISSION_GRANTED
            )
        }
    }

    private fun failPendingLegacyWrite() {
        val old = pendingLegacyResult
        pendingLegacyWrite = null
        pendingLegacyResult = null
        old?.error("permission_pending", "Storage permission request was replaced", null)
    }

    // Android 13+: the session notification (and its Disconnect all action)
    // stays hidden until this is granted. Asked once per process; the service
    // runs either way.
    private fun askNotificationPermission() {
        if (notificationAsked || Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        notificationAsked = true
        if (androidx.core.content.ContextCompat.checkSelfPermission(
                this, android.Manifest.permission.POST_NOTIFICATIONS
            ) != PackageManager.PERMISSION_GRANTED
        ) {
            androidx.core.app.ActivityCompat.requestPermissions(
                this,
                arrayOf(android.Manifest.permission.POST_NOTIFICATIONS),
                REQ_NOTIFICATIONS
            )
        }
    }

    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        // Tap or "Disconnect all" on the session notification.
        val action = intent.getStringExtra(SessionService.EXTRA_ACTION) ?: return
        intent.removeExtra(SessionService.EXTRA_ACTION)
        sessionChannel?.invokeMethod("notificationAction", action)
    }

    private fun publishDownload(
        path: String,
        name: String,
        subdir: String,
        result: MethodChannel.Result
    ) {
        publisher.publish(path, name, subdir) { ok, err ->
            runOnUiThread {
                if (ok != null) {
                    result.success(
                        mapOf("name" to ok.name, "uri" to ok.uri, "location" to ok.location)
                    )
                } else {
                    result.error("publish_failed", err?.message ?: "Publish failed", null)
                }
            }
        }
    }

    companion object {
        private const val REQ_LEGACY_WRITE = 4711
        private const val REQ_NOTIFICATIONS = 4712
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, "termiux/privacy")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setSecure" -> {
                        if (call.argument<Boolean>("secure") == true) {
                            window.setFlags(
                                WindowManager.LayoutParams.FLAG_SECURE,
                                WindowManager.LayoutParams.FLAG_SECURE
                            )
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        }
                        result.success(null)
                    }
                    "setKeepScreenOn" -> {
                        if (call.argument<Boolean>("on") == true) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(messenger, "termiux/dynamic_color")
            .setMethodCallHandler { call, result ->
                if (call.method != "getCorePalette") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                result.success(readSystemCorePalette())
            }

        val networkChannel = MethodChannel(messenger, "termiux/network")
        networkWatcher?.stop()
        networkWatcher = NetworkWatcher(applicationContext) {
            networkChannel.invokeMethod("defaultNetworkChanged", null)
        }.also { it.start() }

        sessionChannel = MethodChannel(messenger, "termiux/session_service")
        SessionService.timeoutListener = {
            sessionChannel?.invokeMethod("serviceTimedOut", null)
        }
        sessionChannel!!.setMethodCallHandler { call, result ->
                val intent = android.content.Intent(this, SessionService::class.java)
                when (call.method) {
                    "start" -> {
                        askNotificationPermission()
                        intent.putExtra("count", call.argument<Int>("count") ?: 1)
                        try {
                            androidx.core.content.ContextCompat.startForegroundService(this, intent)
                            result.success(null)
                        } catch (e: IllegalStateException) {
                            // Android 12+: not allowed to start from the background.
                            result.error("fgs_not_allowed", e.message, null)
                        }
                    }
                    "stop" -> {
                        // Not stopService(): if the matching start has not
                        // reached startForeground yet, the service would die
                        // first and Android would kill the app. ACTION_STOP
                        // goes through the same startForegroundService path.
                        intent.action = SessionService.ACTION_STOP
                        try {
                            androidx.core.content.ContextCompat.startForegroundService(this, intent)
                        } catch (e: IllegalStateException) {
                            // Background: the service cannot be started, so
                            // fall back to a plain stop.
                            stopService(android.content.Intent(this, SessionService::class.java))
                        }
                        result.success(null)
                    }
                    "getInitialAction" -> {
                        val action = launchAction
                        launchAction = null
                        result.success(action)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(messenger, "termiux/downloads")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "publish" -> {}
                    "list" -> {
                        val sub = call.argument<String>("subdir") ?: ""
                        val prefix = call.argument<String>("prefix") ?: ""
                        publisher.asyncRead({ publisher.list(sub, prefix) }) { rows, err ->
                            runOnUiThread {
                                if (rows != null) {
                                    result.success(rows.map {
                                        mapOf("name" to it.name, "uri" to it.uri)
                                    })
                                } else {
                                    result.error("list_failed", err?.message ?: "List failed", null)
                                }
                            }
                        }
                        return@setMethodCallHandler
                    }
                    "delete" -> {
                        val uri = call.argument<String>("uri")
                        if (uri == null) {
                            result.error("bad_args", "uri required", null)
                            return@setMethodCallHandler
                        }
                        publisher.async({ publisher.delete(uri) }) { _, err ->
                            runOnUiThread {
                                if (err == null) result.success(null)
                                else result.error(
                                    if (err is DownloadsPublisher.BadUri) "bad_args" else "delete_failed",
                                    err.message ?: "Delete failed", null
                                )
                            }
                        }
                        return@setMethodCallHandler
                    }
                    "read" -> {
                        val uri = call.argument<String>("uri")
                        if (uri == null) {
                            result.error("bad_args", "uri required", null)
                            return@setMethodCallHandler
                        }
                        publisher.asyncRead({ publisher.read(uri) }) { bytes, err ->
                            runOnUiThread {
                                if (bytes != null) result.success(bytes)
                                else result.error(
                                    if (err is DownloadsPublisher.BadUri) "bad_args" else "read_failed",
                                    err?.message ?: "Read failed", null
                                )
                            }
                        }
                        return@setMethodCallHandler
                    }
                    else -> {
                        result.notImplemented()
                        return@setMethodCallHandler
                    }
                }
                val subdir = call.argument<String>("subdir") ?: ""
                val path = call.argument<String>("path")
                val name = call.argument<String>("name")
                if (path == null || name == null) {
                    result.error("bad_args", "path and name required", null)
                    return@setMethodCallHandler
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q ||
                    androidx.core.content.ContextCompat.checkSelfPermission(
                        this, android.Manifest.permission.WRITE_EXTERNAL_STORAGE
                    ) == android.content.pm.PackageManager.PERMISSION_GRANTED
                ) {
                    publishDownload(path, name, subdir, result)
                } else {
                    // API 24-28 only: public Downloads needs the legacy permission.
                    failPendingLegacyWrite()
                    pendingLegacyResult = result
                    pendingLegacyWrite = { granted ->
                        if (granted) {
                            publishDownload(path, name, subdir, result)
                        } else {
                            result.error("permission_denied", "Storage permission denied", null)
                        }
                    }
                    androidx.core.app.ActivityCompat.requestPermissions(
                        this,
                        arrayOf(android.Manifest.permission.WRITE_EXTERNAL_STORAGE),
                        REQ_LEGACY_WRITE
                    )
                }
            }

        MethodChannel(messenger, "termiux/app_icon")
            .setMethodCallHandler { call, result ->
                val ns = "com.sliverexes.termiux.IconAlias"
                val pm = packageManager
                when (call.method) {
                    "get" -> result.success(
                        if (pm.getComponentEnabledSetting(ComponentName(packageName, ns + "2")) ==
                            PackageManager.COMPONENT_ENABLED_STATE_ENABLED) 2 else 1
                    )
                    "set" -> {
                        val icon = call.argument<Int>("icon")
                        if (icon != 1 && icon != 2) {
                            result.error("bad_args", "icon must be 1 or 2", null)
                            return@setMethodCallHandler
                        }
                        // Enable the new alias first so a launcher entry always exists.
                        for (n in listOf(icon, 3 - icon!!)) {
                            pm.setComponentEnabledSetting(
                                ComponentName(packageName, ns + n),
                                if (n == icon) PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                                else PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                                PackageManager.DONT_KILL_APP
                            )
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(messenger, "termiux/native")
            .setMethodCallHandler { call, result ->
                if (call.method != "nativeLibraryDir") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                result.success(applicationInfo.nativeLibraryDir)
            }
    }

    private fun readSystemCorePalette(): IntArray? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            return null
        }
        val palettes = listOf(
            "system_accent1",
            "system_accent2",
            "system_accent3",
            "system_neutral1",
            "system_neutral2"
        )
        val tones = listOf(1000, 900, 800, 700, 600, 500, 400, 300, 200, 100, 50, 10, 0)
        val colors = ArrayList<Int>(palettes.size * tones.size)
        for (palette in palettes) {
            for (tone in tones) {
                val resourceId = resources.getIdentifier(
                    "${palette}_$tone",
                    "color",
                    "android"
                )
                if (resourceId == 0) {
                    return null
                }
                colors.add(resources.getColor(resourceId, null))
            }
        }
        return colors.toIntArray()
    }
}
