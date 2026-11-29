package com.sliverexes.termiux

import android.content.ContentValues
import android.content.Context
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import java.io.File
import java.io.FileInputStream
import java.io.IOException
import java.util.concurrent.Executors

/**
 * Copies a finished download from an app-private temp file into the public
 * Downloads/Termiux folder.
 *
 * API 29+: MediaStore.Downloads (scoped storage, no permission needed). The
 * row is inserted with IS_PENDING=1, filled, then published; on any failure
 * the pending row is deleted. MediaStore renames on name collisions.
 * API < 29: plain file copy into the public Downloads dir (needs
 * WRITE_EXTERNAL_STORAGE, declared with maxSdkVersion=28 and requested by
 * the caller).
 *
 * All I/O runs on a single background thread; [publish] never blocks.
 */
class DownloadsPublisher(private val context: Context) {
    class Published(val name: String, val uri: String, val location: String)

    private val executor = Executors.newSingleThreadExecutor()

    fun publish(
        tempPath: String,
        name: String,
        onDone: (Published?, Throwable?) -> Unit
    ) {
        executor.execute {
            try {
                val src = File(tempPath)
                require(src.isFile) { "Temp file missing" }
                val safe = sanitize(name)
                val out = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    viaMediaStore(src, safe)
                } else {
                    viaLegacyFile(src, safe)
                }
                onDone(out, null)
            } catch (t: Throwable) {
                onDone(null, t)
            }
        }
    }

    private fun sanitize(name: String): String {
        val base = name.substringAfterLast('/').substringAfterLast('\\').trim()
        return if (base.isEmpty() || base == "." || base == "..") "download" else base
    }

    private fun viaMediaStore(src: File, name: String): Published {
        val resolver = context.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Downloads.DISPLAY_NAME, name)
            put(
                MediaStore.Downloads.RELATIVE_PATH,
                Environment.DIRECTORY_DOWNLOADS + "/Termiux"
            )
            put(MediaStore.Downloads.IS_PENDING, 1)
        }
        val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
            ?: throw IOException("MediaStore insert failed")
        try {
            val os = resolver.openOutputStream(uri, "w")
                ?: throw IOException("Cannot open output stream")
            os.use { o -> FileInputStream(src).use { it.copyTo(o) } }
            val done = ContentValues().apply {
                put(MediaStore.Downloads.IS_PENDING, 0)
            }
            resolver.update(uri, done, null, null)
        } catch (t: Throwable) {
            try {
                resolver.delete(uri, null, null)
            } catch (_: Throwable) {
            }
            throw t
        }
        // MediaStore may have renamed the file ("name (1).ext").
        var finalName = name
        resolver.query(
            uri,
            arrayOf(MediaStore.Downloads.DISPLAY_NAME),
            null,
            null,
            null
        )?.use { c -> if (c.moveToFirst()) finalName = c.getString(0) ?: name }
        return Published(finalName, uri.toString(), "Downloads/Termiux/$finalName")
    }

    @Suppress("DEPRECATION")
    private fun viaLegacyFile(src: File, name: String): Published {
        val dir = File(
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS),
            "Termiux"
        )
        if (!dir.isDirectory && !dir.mkdirs()) {
            throw IOException("Cannot create ${dir.path}")
        }
        val dot = name.lastIndexOf('.')
        val stem = if (dot > 0) name.substring(0, dot) else name
        val ext = if (dot > 0) name.substring(dot) else ""
        var target = File(dir, name)
        var n = 1
        while (target.exists()) {
            target = File(dir, "$stem ($n)$ext")
            n++
        }
        try {
            src.copyTo(target)
        } catch (t: Throwable) {
            target.delete()
            throw t
        }
        return Published(
            target.name,
            android.net.Uri.fromFile(target).toString(),
            "Downloads/Termiux/${target.name}"
        )
    }
}
