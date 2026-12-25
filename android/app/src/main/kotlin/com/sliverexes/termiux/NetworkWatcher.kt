package com.sliverexes.termiux

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.os.Build
import android.os.Handler
import android.os.Looper

/**
 * Tells Dart when the device's default network changes (Wi-Fi to mobile data,
 * a new Wi-Fi, back online after losing it), so SSH sessions that rode the old
 * network are checked at once instead of waiting for keepalive timeouts.
 * Additional networks that are not the default one do not count. The first
 * network seen at start-up is only remembered. [onChange] runs on the main
 * thread.
 */
class NetworkWatcher(context: Context, private val onChange: () -> Unit) {
    private val manager = context.getSystemService(ConnectivityManager::class.java)
    private val main = Handler(Looper.getMainLooper())
    private var current: Network? = null
    private var seeded = false
    private var registered = false

    private val callback = object : ConnectivityManager.NetworkCallback() {
        override fun onAvailable(network: Network) {
            main.post {
                val changed = seeded && network != current
                current = network
                seeded = true
                if (changed) onChange()
            }
        }

        override fun onLost(network: Network) {
            main.post { if (network == current) current = null }
        }
    }

    fun start() {
        if (registered || manager == null || Build.VERSION.SDK_INT < Build.VERSION_CODES.N) return
        try {
            manager.registerDefaultNetworkCallback(callback)
            registered = true
        } catch (e: RuntimeException) {
            // Not allowed or the system refused: sessions fall back to keepalive timeouts.
        }
    }

    fun stop() {
        if (!registered) return
        registered = false
        try {
            manager?.unregisterNetworkCallback(callback)
        } catch (e: IllegalArgumentException) {
            // Already unregistered.
        }
    }
}
