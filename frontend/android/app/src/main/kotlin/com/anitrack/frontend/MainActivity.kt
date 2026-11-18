package com.anitrack.frontend

import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.anitrack/lifecycle"

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        optimizeForHighRefreshRate()
    }

    private fun optimizeForHighRefreshRate() {
        // Android 6+ (API 23): Set preferred display mode to highest available refresh rate
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val modes = display?.supportedModes ?: return
            var maxMode = modes[0]
            for (mode in modes) {
                if (mode.refreshRate > maxMode.refreshRate) {
                    maxMode = mode
                }
            }
            if (maxMode.refreshRate >= 90f) {
                val params = window.attributes
                params.preferredDisplayModeId = maxMode.modeId
                window.attributes = params
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "moveToBackground") {
                moveTaskToBack(true)
                result.success(true)
            } else {
                result.notImplemented()
            }
        }
    }
}
