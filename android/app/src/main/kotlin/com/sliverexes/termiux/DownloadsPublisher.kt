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
 * I/O runs on two background threads, so a big read or list cannot delay a
 * publish or delete; [publish] never blocks.
 */
class DownloadsPublisher(private val context: Context) {
    class Published(val name: String, val uri: String, val location: String)
    class Entry(val name: String, val uri: String)

    /** A uri that is outside the folders this app may touch. */
    class BadUri(message: String) : IllegalArgumentException(message)

    // publish and delete on one thread, read and list on the other.
    private val executor = Executors.newSingleThreadExecutor { r -> Thread(r, "termiux-downloads").apply { isDaemon = true } }
    private val readExecutor = Executors.newSingleThreadExecutor { r -> Thread(r, "termiux-downloads-read").apply { isDaemon = true } }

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

    /** Runs [block] on the publish/delete thread; [onDone] gets the value or the error. */
    fun <T> async(block: () -> T, onDone: (T?, Throwable?) -> Unit) = run(executor, block, onDone)

    /** Like [async], on the read/list thread. */
    fun <T> asyncRead(block: () -> T, onDone: (T?, Throwable?) -> Unit) = run(readExecutor, block, onDone)

    private fun <T> run(
        ex: java.util.concurrent.Executor,
        block: () -> T,
        onDone: (T?, Throwable?) -> Unit
    ) {
        ex.execute {
            try {
                onDone(block(), null)
            } catch (t: Throwable) {
                onDone(null, t)
            }
        }
    }

    private fun relDir(subdir: String): String {
        val clean = subdir.split('/', '\\')
            .map { seg ->
                seg.filter { !it.isISOControl() }
                    .map { if (it in "\":*?\"<>|") '_' else it }
                    .joinToString("")
                    .trim()
            }
            .filter { it.isNotEmpty() && it != "." && it != ".." }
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

    /**
     * file: uris only under Download/Termiux (canonical path, so ".." and
     * symlinks cannot escape); content: uris only from MediaStore.Downloads.
     * Anything else is rejected, so a bad string can never reach the app's
     * private files such as the vault.
     */
    @Suppress("DEPRECATION")
    private fun checkUri(u: android.net.Uri): android.net.Uri {
        when (u.scheme) {
            "file" -> {
                val path = u.path ?: throw BadUri("Malformed file uri")
                val root = File(
                    Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS),
                    "Termiux"
                ).canonicalFile
                val f = File(path).canonicalFile
                if (!f.path.startsWith(root.path + File.separator)) {
                    throw BadUri("File is outside Downloads/Termiux")
                }
            }
            "content" -> {
                val segs = u.pathSegments
                if (u.authority != MediaStore.AUTHORITY || segs.size < 3 ||
                    segs[0] != "external" || segs[1] != "downloads"
                ) {
                    throw BadUri("Not a MediaStore.Downloads uri")
                }
            }
            else -> throw BadUri("Unsupported uri scheme")
        }
        return u
    }

    fun delete(uri: String) {
        val u = checkUri(android.net.Uri.parse(uri))
        if (u.scheme == "file") {
            File(u.path!!).delete()
        } else {
            context.contentResolver.delete(u, null, null)
        }
    }

    fun read(uri: String): ByteArray {
        val u = checkUri(android.net.Uri.parse(uri))
        if (u.scheme == "file") {
            val f = File(u.path!!)
            if (f.length() > MAX_READ) throw IOException("File is larger than 64 MiB")
            return f.readBytes()
        }
        val s = context.contentResolver.openInputStream(u)
            ?: throw IOException("Cannot open input stream")
        return s.use { input ->
            val out = java.io.ByteArrayOutputStream()
            val buf = ByteArray(64 * 1024)
            while (true) {
                val n = input.read(buf)
                if (n < 0) break
                if (out.size() + n > MAX_READ) throw IOException("File is larger than 64 MiB")
                out.write(buf, 0, n)
            }
            out.toByteArray()
        }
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
        // createNewFile claims the name atomically, so a concurrent writer
        // cannot take it between the check and the copy.
        var target = File(dir, name)
        var n = 1
        while (!target.createNewFile()) {
            target = File(dir, "$stem ($n)$ext")
            n++
        }
        try {
            src.copyTo(target, overwrite = true)
        } catch (t: Throwable) {
            target.delete()
            throw t
        }
        // Make it show up in Files/Downloads apps without waiting for a rescan.
        android.media.MediaScannerConnection.scanFile(
            context, arrayOf(target.path), null, null
        )
        return Published(
            target.name,
            android.net.Uri.fromFile(target).toString(),
            "Downloads/${relDir(subdir)}/${target.name}"
        )
    }

    companion object {
        private const val MAX_READ = 64L * 1024 * 1024
    }
}
