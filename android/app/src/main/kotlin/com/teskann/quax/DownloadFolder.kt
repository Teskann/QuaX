package com.teskann.quax

import android.content.Context
import android.net.Uri
import android.webkit.MimeTypeMap
import androidx.documentfile.provider.DocumentFile
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.io.File
import java.io.IOException

/** Saves files to the folder the user picked, through its content:// URI: Android refuses most of the paths. */
object DownloadFolder {
    fun register(context: Context, messenger: BinaryMessenger) {
        // Off the main thread, as a recording may be long to copy
        val queue = messenger.makeBackgroundTaskQueue()
        MethodChannel(messenger, "download_folder", StandardMethodCodec.INSTANCE, queue)
            .setMethodCallHandler { call, result ->
                val folder = DocumentFile.fromTreeUri(context, Uri.parse(call.argument("folder")))!!
                when (call.method) {
                    "canWrite" -> result.success(folder.canWrite())
                    "save" -> try {
                        save(context, folder, call.argument("fileName")!!, File(call.argument<String>("sourcePath")!!))
                        result.success(null)
                    } catch (e: IOException) {
                        result.error("save_failed", e.message, null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun save(context: Context, folder: DocumentFile, fileName: String, source: File) {
        // Android adds an extension to the name when it does not match the type
        val type = MimeTypeMap.getSingleton().getMimeTypeFromExtension(File(fileName).extension.lowercase())
        val file = folder.createFile(type ?: "application/octet-stream", fileName)
            ?: throw IOException("Cannot create $fileName")
        try {
            context.contentResolver.openOutputStream(file.uri)!!.use { output ->
                source.inputStream().use { it.copyTo(output) }
            }
        } catch (e: Exception) {
            // Otherwise a truncated file stays when the storage is full
            runCatching { file.delete() }
            throw e
        }
    }
}
