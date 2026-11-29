package com.sliverexes.termiux

import android.os.Build
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// Channel layout (see ARCHITECTURE.md):
//   termiux/privacy        setSecure(secure: bool)   FLAG_SECURE toggle
//   termiux/dynamic_color  getCorePalette()          Material You palette
//   termiux/native         nativeLibraryDir()        path of librclone.so dir
//   termiux/session_service start(count) / stop()    foreground service
// Privacy and dynamic_color are adapted from PVE Manager (MIT, Canary233).
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, "termiux/privacy")
            .setMethodCallHandler { call, result ->
                if (call.method != "setSecure") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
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

        MethodChannel(messenger, "termiux/dynamic_color")
            .setMethodCallHandler { call, result ->
                if (call.method != "getCorePalette") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                result.success(readSystemCorePalette())
            }

        MethodChannel(messenger, "termiux/session_service")
            .setMethodCallHandler { call, result ->
                val intent = android.content.Intent(this, SessionService::class.java)
                when (call.method) {
                    "start" -> {
                        intent.putExtra("count", call.argument<Int>("count") ?: 1)
                        androidx.core.content.ContextCompat.startForegroundService(this, intent)
                        result.success(null)
                    }
                    "stop" -> {
                        stopService(intent)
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
