package com.senshilabs.teorix

import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.senshilabs.teorix/app_update"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName).setMethodCallHandler { call, result ->
            if (call.method == "openStore") {
                try {
                    val url = call.argument<String>("url") ?: "market://details?id=$packageName"
                    val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        if (url.startsWith("market://") || url.contains("play.google.com")) setPackage("com.android.vending")
                    }
                    startActivity(intent)
                    result.success("store_opened")
                } catch (e: Exception) {
                    result.error("store_failed", e.message, null)
                }
            } else {
                result.notImplemented()
            }
        }
    }
}
