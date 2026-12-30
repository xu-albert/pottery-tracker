package com.potterytracker.pottery_tracker

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.UUID
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
  companion object {
    private const val CHANNEL = "com.albertxu.potterytracker/local_backup"
    private const val REQ_EXPORT_ARCHIVE = 9201
    private const val REQ_IMPORT_ARCHIVE = 9202
    private val ZIP_MIME_TYPES = arrayOf(
      "application/zip",
      "application/x-zip-compressed",
      "application/octet-stream",
    )
  }

  private val ioExecutor = Executors.newSingleThreadExecutor()
  private val mainHandler = Handler(Looper.getMainLooper())
  private var pendingResult: MethodChannel.Result? = null
  private var pendingExportSourcePath: String? = null

  override fun onDestroy() {
    ioExecutor.shutdownNow()
    super.onDestroy()
  }

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
      .setMethodCallHandler { call, result ->
        when (call.method) {
          "exportArchiveToPicker" -> {
            val tempZipPath = call.argument<String>("tempZipPath")
            val suggestedName =
              call.argument<String>("suggestedFileName") ?: "potter-journal-backup.zip"
            if (tempZipPath == null) {
              result.error("invalid_args", "Missing tempZipPath", null)
              return@setMethodCallHandler
            }
            if (pendingResult != null) {
              result.error("busy", "A picker is already open", null)
              return@setMethodCallHandler
            }
            pendingResult = result
            pendingExportSourcePath = tempZipPath
            val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
              addCategory(Intent.CATEGORY_OPENABLE)
              type = "application/zip"
              putExtra(Intent.EXTRA_TITLE, suggestedName)
            }
            try {
              startActivityForResult(intent, REQ_EXPORT_ARCHIVE)
            } catch (e: Exception) {
              pendingResult = null
              pendingExportSourcePath = null
              result.error("picker_unavailable", e.message, null)
            }
          }

          "pickArchiveToImport" -> {
            if (pendingResult != null) {
              result.error("busy", "A picker is already open", null)
              return@setMethodCallHandler
            }
            pendingResult = result
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
              addCategory(Intent.CATEGORY_OPENABLE)
              type = "*/*"
              putExtra(Intent.EXTRA_MIME_TYPES, ZIP_MIME_TYPES)
            }
            try {
              startActivityForResult(intent, REQ_IMPORT_ARCHIVE)
            } catch (e: Exception) {
              pendingResult = null
              result.error("picker_unavailable", e.message, null)
            }
          }

          "isICloudAvailable" -> {
            result.success(mapOf("available" to false, "reason" to "unsupported_platform"))
          }

          "writeICloudVaultFile",
          "readICloudVaultFile",
          "listICloudVaultFiles",
          "deleteICloudVaultFile",
          "deleteICloudVaultAll" -> {
            result.error("unsupported_platform", "iCloud Drive is only available on iOS", null)
          }

          else -> result.notImplemented()
        }
      }
  }

  @Deprecated("Uses ActivityResult for FlutterActivity compatibility")
  override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
    super.onActivityResult(requestCode, resultCode, data)
    if (requestCode != REQ_EXPORT_ARCHIVE && requestCode != REQ_IMPORT_ARCHIVE) return
    val callback = pendingResult
    pendingResult = null
    val sourcePath = pendingExportSourcePath
    pendingExportSourcePath = null

    if (callback == null) return
    if (resultCode != Activity.RESULT_OK || data?.data == null) {
      callback.success(null)
      return
    }
    val uri: Uri = data.data!!
    ioExecutor.execute {
      if (requestCode == REQ_EXPORT_ARCHIVE) {
        try {
          val src = File(sourcePath ?: "")
          contentResolver.openOutputStream(uri)?.use { out ->
            src.inputStream().use { input -> input.copyTo(out) }
          } ?: throw IllegalStateException("Unable to open output stream")
          mainHandler.post { callback.success(uri.lastPathSegment ?: "backup.zip") }
        } catch (e: Exception) {
          mainHandler.post { callback.error("io_error", e.message, null) }
        }
      } else {
        val dest = File(cacheDir, "import-${UUID.randomUUID()}.zip")
        try {
          contentResolver.openInputStream(uri)?.use { input ->
            dest.outputStream().use { out -> input.copyTo(out) }
          } ?: throw IllegalStateException("Unable to open input stream")
          mainHandler.post { callback.success(dest.absolutePath) }
        } catch (e: Exception) {
          if (dest.exists()) dest.delete()
          mainHandler.post { callback.error("io_error", e.message, null) }
        }
      }
    }
  }
}
