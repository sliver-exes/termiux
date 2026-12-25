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
    class Entry(val name: String, val uri: String)

    private val executor = Executors.newSingleThreadExecutor { r -> Thread(r, "termiux-downloads").apply { isDaemon = true } }

    fun publish(
        tempPath: String,
        name: String,
        subdir: String = "",
        onDone: (Published?, Throwable?) -> Unit
    ) {
        executor.execute {
            try {
                val src = File(tempPath)
                require(src.isFile) { "Temp file missing" }
                val safe = sanitize(name)
                val out = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    viaMediaStore(src, safe, subdir)
                } else {
                    viaLegacyFile(src, safe, subdir)
                }
                onDone(out, null)
            } catch (t: Throwable) {
                onDone(null, t)
            }
        }
    }

    /** Runs [block] on the I/O thread; [onDone] gets the value or the error. */
    fun <T> async(block: () -> T, onDone: (T?, Throwable?) -> Unit) {
        executor.execute {
            try {
                onDone(block(), null)
            } catch (t: Throwable) {
                onDone(null, t)
            }
        }
    }

    private fun relDir(subdir: String): String {
        val clean = subdir.trim('/').split('/').filter { it.isNotEmpty() && it != ".." }
        return (listOf("Termiux") + clean).joinToString("/")
    }

    /**
     * Files in Downloads/Termiux[/subdir] whose name starts with [prefix].
     * MediaStore only shows an app the rows it created, so after a reinstall
     * its answer is empty; the folder on disk is scanned as well and any file
     * the MediaStore did not report is added (readable as a file: URI).
     */
    @Suppress("DEPRECATION")
    fun list(subdir: String, prefix: String): List<Entry> {
        val rel = relDir(subdir)
        val out = ArrayList<Entry>()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val like = prefix.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_") + "%"
            context.contentResolver.query(
                MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                arrayOf(MediaStore.Downloads._ID, MediaStore.Downloads.DISPLAY_NAME),
                MediaStore.Downloads.RELATIVE_PATH + " = ? AND " +
                    MediaStore.Downloads.DISPLAY_NAME + " LIKE ? ESCAPE '\\'",
                arrayOf(Environment.DIRECTORY_DOWNLOADS + "/" + rel + "/", like),
                null
            )?.use { c ->
                while (c.moveToNext()) {
                    val uri = android.content.ContentUris.withAppendedId(
                        MediaStore.Downloads.EXTERNAL_CONTENT_URI, c.getLong(0)
                    )
                    out.add(Entry(c.getString(1), uri.toString()))
                }
            }
        }
        val seen = out.map { it.name }.toHashSet()
        val dir = File(
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS),
            rel
        )
        // Not readable on every Android version (scoped storage): then the
        // scan simply finds nothing more.
        val onDisk: Array<File>? = try {
            dir.listFiles()
        } catch (_: SecurityException) {
            null
        }
        (onDisk ?: emptyArray())
            .filter {
                it.isFile && it.canRead() && it.name.startsWith(prefix) &&
                    !it.name.endsWith(".part") && it.name !in seen
            }
            .forEach { out.add(Entry(it.name, android.net.Uri.fromFile(it).toString())) }
        return out
    }

    fun delete(uri: String) {
        val u = android.net.Uri.parse(uri)
        if (u.scheme == "file") {
            File(u.path!!).delete()
        } else {
            context.contentResolver.delete(u, null, null)
        }
    }

    fun read(uri: String): ByteArray {
        val u = android.net.Uri.parse(uri)
        if (u.scheme == "file") return File(u.path!!).readBytes()
        val s = context.contentResolver.openInputStream(u)
            ?: throw IOException("Cannot open input stream")
        return s.use { it.readBytes() }
    }

    private fun sanitize(name: String): String {
        val base = name.substringAfterLast('/').substringAfterLast('\\').trim()
        return if (base.isEmpty() || base == "." || base == "..") "download" else base
    }

    private fun viaMediaStore(src: File, name: String, subdir: String): Published {
        val resolver = context.contentResolver
        val values = ContentValues().apply {
            put(MediaStore.Downloads.DISPLAY_NAME, name)
            put(
                MediaStore.Downloads.RELATIVE_PATH,
                Environment.DIRECTORY_DOWNLOADS + "/" + relDir(subdir)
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
        return Published(finalName, uri.toString(), "Downloads/${relDir(subdir)}/$finalName")
    }

    @Suppress("DEPRECATION")
    private fun viaLegacyFile(src: File, name: String, subdir: String): Published {
        val dir = File(
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS),
            relDir(subdir)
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
            "Downloads/${relDir(subdir)}/${target.name}"
        )
    }
}
