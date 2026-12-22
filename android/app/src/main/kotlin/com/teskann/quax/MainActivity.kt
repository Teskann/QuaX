package com.teskann.quax

import android.app.ActivityManager
import android.content.Intent
import android.content.pm.PackageManager
import android.media.MediaCodecList
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Bundle
import android.widget.Toast
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val CHANNEL = "browser_resolver"
    private val sharedLinkRegex = Regex(
        "https?://(?:[\\w-]+\\.)*(?:x\\.com|twitter\\.com|t\\.co|fxtwitter\\.com|vxtwitter\\.com|fixupx\\.com)(?:[/?#]\\S*)?"
    )

    override fun onCreate(savedInstanceState: Bundle?) {
        intent = sharedLinkAsViewIntent(intent)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(sharedLinkAsViewIntent(intent))
    }

    private fun sharedLinkAsViewIntent(intent: Intent): Intent {
        if (intent.action != Intent.ACTION_SEND) return intent
        val link = intent.getStringExtra(Intent.EXTRA_TEXT)
            ?.let { sharedLinkRegex.find(it)?.value }
            ?: return intent
        return Intent(Intent.ACTION_VIEW, android.net.Uri.parse(link))
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        flutterEngine.plugins.add(WebViewUserAgentMetadata())

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "scanMediaFile") {
                    val path = call.argument<String>("path")
                    if (path != null) {
                        MediaScannerConnection.scanFile(context, arrayOf(path), null) { _, _ ->
                            result.success(null)
                        }
                    } else {
                        result.error("INVALID_ARGUMENT", "Path is null", null)
                    }
                } else if (call.method == "getDefaultBrowser") {
                    val intent = Intent(Intent.ACTION_VIEW).apply {
                        data = android.net.Uri.parse("https://")
                    }
                    val resolveInfo = packageManager.resolveActivity(
                        intent,
                        PackageManager.MATCH_DEFAULT_ONLY
                    )
                    if (resolveInfo != null) {
                        result.success(resolveInfo.activityInfo.packageName)
                    } else {
                        result.success(null)
                    }
                } else if (call.method == "enableWebViewPopups") {
                    WebViewPopups.install(this)
                    result.success(null)
                } else if (call.method == "showToast") {
                    Toast.makeText(this, call.arguments as String, Toast.LENGTH_LONG).show()
                    result.success(null)
                } else if (call.method == "getSdkInt") {
                    result.success(Build.VERSION.SDK_INT)
                } else if (call.method == "getVideoHardware") {
                    val activityManager = getSystemService(ACTIVITY_SERVICE) as ActivityManager
                    result.success(mapOf(
                        "heapLimitMb" to activityManager.memoryClass,
                        "maxHardwareDecoders" to maxHardwareDecoders("video/avc"),
                    ))
                }
            }
    }

    private fun maxHardwareDecoders(mime: String): Int =
        MediaCodecList(MediaCodecList.REGULAR_CODECS).codecInfos
            .filter { !it.isEncoder && it.supportedTypes.any { type -> type.equals(mime, ignoreCase = true) } }
            .filter { Build.VERSION.SDK_INT < Build.VERSION_CODES.Q || it.isHardwareAccelerated }
            .maxOfOrNull { it.getCapabilitiesForType(mime).maxSupportedInstances } ?: 0
}
