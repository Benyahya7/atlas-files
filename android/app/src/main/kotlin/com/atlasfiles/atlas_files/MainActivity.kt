package com.atlasfiles.atlas_files

import android.content.Context
import android.app.AppOpsManager
import android.app.usage.StorageStatsManager
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.drawable.BitmapDrawable
import android.os.Process
import android.os.storage.StorageManager
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.media.MediaMetadataRetriever
import android.os.ParcelFileDescriptor
import android.view.View
import android.widget.FrameLayout
import android.widget.MediaController
import android.widget.VideoView
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.io.ByteArrayOutputStream
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.StatFs
import android.provider.Settings
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "atlas_files/video_view", VideoViewFactory()
        )
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "atlas_files/native")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "hasAllFilesAccess" -> {
                            val granted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                                Environment.isExternalStorageManager()
                            } else {
                                true
                            }
                            result.success(granted)
                        }
                        "requestAllFilesAccess" -> {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R &&
                                !Environment.isExternalStorageManager()
                            ) {
                                val intent = Intent(
                                    Settings.ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION
                                ).apply {
                                    data = Uri.parse("package:$packageName")
                                }
                                try {
                                    startActivity(intent)
                                } catch (e: Exception) {
                                    startActivity(
                                        Intent(Settings.ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION)
                                    )
                                }
                            }
                            result.success(true)
                        }
                        "storageInfo" -> {
                            val root = Environment.getExternalStorageDirectory()
                            val stat = StatFs(root.absolutePath)
                            result.success(
                                mapOf(
                                    "root" to root.absolutePath,
                                    "total" to stat.totalBytes,
                                    "free" to stat.availableBytes
                                )
                            )
                        }
                        "appDir" -> result.success(filesDir.absolutePath)
                        "installedPackages" -> {
                            val pkgs = packageManager
                                .getInstalledPackages(0)
                                .map { it.packageName }
                            result.success(pkgs)
                        }
                        "openFile" -> {
                            val path = call.argument<String>("path") ?: ""
                            result.success(openFile(path))
                        }
                        "shareFiles" -> {
                            @Suppress("UNCHECKED_CAST")
                            val paths = call.argument<List<String>>("paths") ?: emptyList()
                            result.success(shareFiles(paths))
                        }
                        "videoThumbnail" -> {
                            val path = call.argument<String>("path") ?: ""
                            result.success(videoThumbnail(path))
                        }
                        "videoInfo" -> {
                            val path = call.argument<String>("path") ?: ""
                            result.success(videoDurationMs(path))
                        }
                        "pdfInfo" -> {
                            val path = call.argument<String>("path") ?: ""
                            result.success(pdfPageCount(path))
                        }
                        "pdfPage" -> {
                            val path = call.argument<String>("path") ?: ""
                            val page = call.argument<Int>("page") ?: 0
                            val width = call.argument<Int>("width") ?: 1080
                            result.success(pdfRenderPage(path, page, width))
                        }
                        "listApps" -> result.success(listApps())
                        "appIcon" -> {
                            val pkg = call.argument<String>("package") ?: ""
                            result.success(appIconPng(pkg))
                        }
                        "hasUsageAccess" -> result.success(hasUsageAccess())
                        "requestUsageAccess" -> {
                            try {
                                startActivity(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS))
                                result.success(true)
                            } catch (e: Exception) {
                                result.success(false)
                            }
                        }
                        "uninstallApp" -> {
                            val pkg = call.argument<String>("package") ?: ""
                            try {
                                startActivity(Intent(Intent.ACTION_DELETE).apply {
                                    data = Uri.parse("package:$pkg")
                                })
                                result.success(true)
                            } catch (e: Exception) {
                                result.success(false)
                            }
                        }
                        "appSettings" -> {
                            val pkg = call.argument<String>("package") ?: ""
                            try {
                                startActivity(
                                    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                                        data = Uri.parse("package:$pkg")
                                    }
                                )
                                result.success(true)
                            } catch (e: Exception) {
                                result.success(false)
                            }
                        }
                        "openApp" -> {
                            val pkg = call.argument<String>("package") ?: ""
                            val intent = packageManager.getLaunchIntentForPackage(pkg)
                            if (intent != null) {
                                startActivity(intent)
                                result.success(true)
                            } else {
                                result.success(false)
                            }
                        }
                        "imageThumbnail" -> {
                            val path = call.argument<String>("path") ?: ""
                            Thread {
                                val bytes = imageThumbnail(path)
                                runOnUiThread { result.success(bytes) }
                            }.start()
                        }
                        "hashImages" -> {
                            @Suppress("UNCHECKED_CAST")
                            val paths = call.argument<List<String>>("paths") ?: emptyList()
                            // Hash on a background pool: method channel runs on
                            // the main thread, decoding there froze the UI.
                            Thread {
                                val results = hashImagesParallel(paths)
                                runOnUiThread { result.success(results) }
                            }.start()
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("native_error", e.message, null)
                }
            }
    }

    private fun mimeFor(file: File): String {
        val ext = file.extension.lowercase()
        if (ext == "apk") return "application/vnd.android.package-archive"
        return MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext) ?: "*/*"
    }

    private fun uriFor(file: File): Uri =
        FileProvider.getUriForFile(this, "$packageName.fileprovider", file)

    private fun openFile(path: String): Boolean {
        val file = File(path)
        if (!file.exists()) return false
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uriFor(file), mimeFor(file))
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        return try {
            startActivity(intent)
            true
        } catch (e: Exception) {
            // No app for that type: offer the chooser with a generic type.
            try {
                val chooser = Intent.createChooser(
                    Intent(Intent.ACTION_VIEW).apply {
                        setDataAndType(uriFor(file), "*/*")
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    },
                    "Open with"
                ).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
                startActivity(chooser)
                true
            } catch (e2: Exception) {
                false
            }
        }
    }

    private fun shareFiles(paths: List<String>): Boolean {
        val files = paths.map { File(it) }.filter { it.exists() && it.isFile }
        if (files.isEmpty()) return false
        val uris = ArrayList(files.map { uriFor(it) })
        val intent = if (uris.size == 1) {
            Intent(Intent.ACTION_SEND).apply {
                type = mimeFor(files[0])
                putExtra(Intent.EXTRA_STREAM, uris[0])
            }
        } else {
            Intent(Intent.ACTION_SEND_MULTIPLE).apply {
                type = "*/*"
                putParcelableArrayListExtra(Intent.EXTRA_STREAM, uris)
            }
        }
        intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        val chooser = Intent.createChooser(intent, "Share").apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        startActivity(chooser)
        return true
    }
    private fun hasUsageAccess(): Boolean {
        val appOps = getSystemService(Context.APP_OPS_SERVICE) as AppOpsManager
        val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            appOps.unsafeCheckOpNoThrow(
                AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), packageName
            )
        } else {
            @Suppress("DEPRECATION")
            appOps.checkOpNoThrow(
                AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), packageName
            )
        }
        return mode == AppOpsManager.MODE_ALLOWED
    }

    private fun listApps(): List<Map<String, Any?>> {
        val pm = packageManager
        val usage = hasUsageAccess()
        val statsManager = if (usage) {
            getSystemService(Context.STORAGE_STATS_SERVICE) as StorageStatsManager
        } else null
        val apps = pm.getInstalledApplications(0)
        val out = ArrayList<Map<String, Any?>>(apps.size)
        for (app in apps) {
            val pkg = app.packageName
            var version = ""
            var firstInstall = 0L
            var lastUpdate = 0L
            try {
                val info = pm.getPackageInfo(pkg, 0)
                version = info.versionName ?: ""
                firstInstall = info.firstInstallTime
                lastUpdate = info.lastUpdateTime
            } catch (_: Exception) {}
            val apkSize = try {
                File(app.sourceDir).length()
            } catch (_: Exception) { 0L }
            var totalSize = apkSize
            var dataSize = 0L
            var cacheSize = 0L
            if (statsManager != null) {
                try {
                    val stats = statsManager.queryStatsForUid(
                        StorageManager.UUID_DEFAULT, app.uid
                    )
                    totalSize = stats.appBytes + stats.dataBytes
                    dataSize = stats.dataBytes - stats.cacheBytes
                    cacheSize = stats.cacheBytes
                } catch (_: Exception) {}
            }
            out.add(
                mapOf(
                    "label" to pm.getApplicationLabel(app).toString(),
                    "package" to pkg,
                    "version" to version,
                    "sourceDir" to (app.sourceDir ?: ""),
                    "apkSize" to apkSize,
                    "totalSize" to totalSize,
                    "dataSize" to dataSize,
                    "cacheSize" to cacheSize,
                    "system" to (app.flags and ApplicationInfo.FLAG_SYSTEM != 0),
                    "enabled" to app.enabled,
                    "firstInstall" to firstInstall,
                    "lastUpdate" to lastUpdate,
                    "hasUsage" to usage
                )
            )
        }
        return out
    }

    private fun appIconPng(pkg: String): ByteArray? {
        return try {
            val drawable = packageManager.getApplicationIcon(pkg)
            val size = 96
            val bitmap = if (drawable is BitmapDrawable && drawable.bitmap != null) {
                Bitmap.createScaledBitmap(drawable.bitmap, size, size, true)
            } else {
                val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
                val canvas = Canvas(bmp)
                drawable.setBounds(0, 0, size, size)
                drawable.draw(canvas)
                bmp
            }
            val out = ByteArrayOutputStream()
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
            out.toByteArray()
        } catch (e: Exception) {
            null
        }
    }

}


private fun videoThumbnail(path: String): ByteArray? {
    val retriever = MediaMetadataRetriever()
    return try {
        retriever.setDataSource(path)
        var frame = retriever.getFrameAtTime(
            1_000_000, MediaMetadataRetriever.OPTION_CLOSEST_SYNC
        ) ?: retriever.getFrameAtTime(0, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
        if (frame == null) return null
        val targetW = 320
        if (frame.width > targetW) {
            val h = (frame.height * targetW / frame.width).coerceAtLeast(1)
            frame = Bitmap.createScaledBitmap(frame, targetW, h, true)
        }
        val out = ByteArrayOutputStream()
        frame.compress(Bitmap.CompressFormat.JPEG, 80, out)
        out.toByteArray()
    } catch (e: Exception) {
        null
    } finally {
        try { retriever.release() } catch (_: Exception) {}
    }
}

private fun pdfPageCount(path: String): Int {
    val fd = ParcelFileDescriptor.open(
        File(path), ParcelFileDescriptor.MODE_READ_ONLY
    )
    return try {
        val renderer = PdfRenderer(fd)
        val count = renderer.pageCount
        renderer.close()
        count
    } finally {
        fd.close()
    }
}

private fun pdfRenderPage(path: String, pageIndex: Int, targetWidth: Int): ByteArray? {
    val fd = ParcelFileDescriptor.open(
        File(path), ParcelFileDescriptor.MODE_READ_ONLY
    )
    try {
        val renderer = PdfRenderer(fd)
        if (pageIndex < 0 || pageIndex >= renderer.pageCount) {
            renderer.close()
            return null
        }
        val page = renderer.openPage(pageIndex)
        val scale = targetWidth.toFloat() / page.width
        val w = targetWidth
        val h = (page.height * scale).toInt().coerceAtLeast(1)
        val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        bitmap.eraseColor(Color.WHITE)
        page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
        page.close()
        renderer.close()
        val out = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
        return out.toByteArray()
    } finally {
        fd.close()
    }
}

class VideoViewFactory : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val params = args as? Map<*, *>
        val path = params?.get("path") as? String ?: ""
        return VideoPlatformView(context, path)
    }
}

class VideoPlatformView(context: Context, path: String) : PlatformView {
    private val layout = FrameLayout(context)
    private val videoView = VideoView(context)

    init {
        val controller = MediaController(context)
        controller.setAnchorView(videoView)
        videoView.setMediaController(controller)
        videoView.setVideoPath(path)
        layout.addView(
            videoView,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT
            )
        )
        videoView.setOnPreparedListener { it.start() }
        videoView.requestFocus()
    }

    override fun getView(): View = layout

    override fun dispose() {
        try { videoView.stopPlayback() } catch (_: Exception) {}
    }
}


private fun videoDurationMs(path: String): Int {
    val retriever = MediaMetadataRetriever()
    return try {
        retriever.setDataSource(path)
        retriever.extractMetadata(
            MediaMetadataRetriever.METADATA_KEY_DURATION
        )?.toIntOrNull() ?: 0
    } catch (e: Exception) {
        0
    } finally {
        try { retriever.release() } catch (_: Exception) {}
    }
}


// dHash: 9x8 grayscale, compare neighbouring pixels -> 64-bit fingerprint.
private fun hashImage(path: String): Map<String, Any?> {
    return try {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, bounds)
        var sample = 1
        while (bounds.outWidth / (sample * 2) >= 32 &&
            bounds.outHeight / (sample * 2) >= 32
        ) {
            sample *= 2
        }
        val opts = BitmapFactory.Options().apply {
            inSampleSize = sample
            inPreferredConfig = Bitmap.Config.RGB_565
        }
        val decoded = BitmapFactory.decodeFile(path, opts)
            ?: return mapOf("hash" to null, "width" to 0, "height" to 0)
        val small = Bitmap.createScaledBitmap(decoded, 9, 8, true)
        var hash = 0L
        var bit = 0
        for (y in 0 until 8) {
            for (x in 0 until 8) {
                val left = luminance(small.getPixel(x, y))
                val right = luminance(small.getPixel(x + 1, y))
                if (left > right) hash = hash or (1L shl bit)
                bit++
            }
        }
        mapOf(
            "hash" to hash,
            "width" to bounds.outWidth,
            "height" to bounds.outHeight
        )
    } catch (e: Exception) {
        mapOf("hash" to null, "width" to 0, "height" to 0)
    }
}

private fun luminance(pixel: Int): Int {
    val r = (pixel shr 16) and 0xFF
    val g = (pixel shr 8) and 0xFF
    val b = pixel and 0xFF
    return (r * 299 + g * 587 + b * 114) / 1000
}


private val hashPool: java.util.concurrent.ExecutorService =
    java.util.concurrent.Executors.newFixedThreadPool(
        (Runtime.getRuntime().availableProcessors() / 2).coerceIn(2, 3)
    )

private fun hashImagesParallel(paths: List<String>): List<Map<String, Any?>> {
    val futures = paths.map { path ->
        hashPool.submit<Map<String, Any?>> { hashImage(path) }
    }
    return futures.map { future ->
        try {
            // One pathological file must not stall the whole scan.
            future.get(10, java.util.concurrent.TimeUnit.SECONDS)
        } catch (e: Exception) {
            future.cancel(true)
            mapOf("hash" to null, "width" to 0, "height" to 0)
        }
    }
}


private fun imageThumbnail(path: String): ByteArray? {
    return try {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(path, bounds)
        var sample = 1
        while (bounds.outWidth / (sample * 2) >= 256 &&
            bounds.outHeight / (sample * 2) >= 256
        ) {
            sample *= 2
        }
        val opts = BitmapFactory.Options().apply { inSampleSize = sample }
        var bitmap = BitmapFactory.decodeFile(path, opts) ?: return null
        // Apply EXIF rotation so portrait photos are not sideways.
        try {
            val exif = android.media.ExifInterface(path)
            val orientation = exif.getAttributeInt(
                android.media.ExifInterface.TAG_ORIENTATION,
                android.media.ExifInterface.ORIENTATION_NORMAL
            )
            val degrees = when (orientation) {
                android.media.ExifInterface.ORIENTATION_ROTATE_90 -> 90f
                android.media.ExifInterface.ORIENTATION_ROTATE_180 -> 180f
                android.media.ExifInterface.ORIENTATION_ROTATE_270 -> 270f
                else -> 0f
            }
            if (degrees != 0f) {
                val matrix = android.graphics.Matrix().apply { postRotate(degrees) }
                bitmap = Bitmap.createBitmap(
                    bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true
                )
            }
        } catch (e: Exception) {
        }
        val out = java.io.ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.JPEG, 80, out)
        out.toByteArray()
    } catch (e: Exception) {
        null
    }
}
