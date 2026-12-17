package com.anitrack.frontend

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.anitrack/lifecycle"

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        applyRefreshRatePreference()
    }

    override fun onResume() {
        super.onResume()
        applyRefreshRatePreference()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
    }

    private fun isDevicePowerSaveMode(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
            val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager
            return pm?.isPowerSaveMode == true
        }
        return false
    }

    private fun applyRefreshRatePreference() {
        // Android 6+ (API 23): Prefer high refresh rate when available, but yield to
        // system default when OS Battery Saver is active so LTPO/VRR power savings apply.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val params = window.attributes
            if (isDevicePowerSaveMode()) {
                if (params.preferredDisplayModeId != 0) {
                    params.preferredDisplayModeId = 0
                    window.attributes = params
                }
                return
            }
            val activeDisplay = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                display
            } else {
                @Suppress("DEPRECATION")
                windowManager.defaultDisplay
            }
            val modes = activeDisplay?.supportedModes ?: return
            var maxMode = modes[0]
            for (mode in modes) {
                if (mode.refreshRate > maxMode.refreshRate) {
                    maxMode = mode
                }
            }
            if (maxMode.refreshRate >= 90f && params.preferredDisplayModeId != maxMode.modeId) {
                params.preferredDisplayModeId = maxMode.modeId
                window.attributes = params
            }
        }
    }

    private fun openAppNotificationSettings(): Boolean {
        return try {
            val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                    putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                }
            } else {
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.fromParts("package", packageName, null)
                }
            }
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
            true
        } catch (_: Exception) {
            try {
                val fallback = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                    data = Uri.fromParts("package", packageName, null)
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(fallback)
                true
            } catch (_: Exception) {
                false
            }
        }
    }

    private fun setBrandIconVariant(isPro: Boolean): Boolean {
        return try {
            val pm = applicationContext.packageManager
            val freeAlias = ComponentName(packageName, "$packageName.MainLauncherFree")
            val proAlias = ComponentName(packageName, "$packageName.MainLauncherPro")
            val enableTarget = if (isPro) proAlias else freeAlias
            val disableTarget = if (isPro) freeAlias else proAlias

            val currentEnable = pm.getComponentEnabledSetting(enableTarget)
            val currentDisable = pm.getComponentEnabledSetting(disableTarget)
            val targetEnableEffective =
                currentEnable == PackageManager.COMPONENT_ENABLED_STATE_ENABLED ||
                    (!isPro && currentEnable == PackageManager.COMPONENT_ENABLED_STATE_DEFAULT)
            val targetDisableEffective =
                currentDisable == PackageManager.COMPONENT_ENABLED_STATE_DISABLED ||
                    (!isPro && currentDisable == PackageManager.COMPONENT_ENABLED_STATE_DEFAULT)

            if (!targetEnableEffective) {
                pm.setComponentEnabledSetting(
                    enableTarget,
                    PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                    PackageManager.DONT_KILL_APP,
                )
            }
            if (!targetDisableEffective) {
                pm.setComponentEnabledSetting(
                    disableTarget,
                    PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                    PackageManager.DONT_KILL_APP,
                )
            }
            true
        } catch (_: Exception) {
            false
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "moveToBackground" -> {
                    moveTaskToBack(true)
                    result.success(true)
                }
                "exitApp" -> {
                    finishAndRemoveTask()
                    result.success(true)
                }
                "isPowerSaveMode" -> {
                    result.success(isDevicePowerSaveMode())
                }
                "openNotificationSettings" -> {
                    result.success(openAppNotificationSettings())
                }
                "setBrandIconVariant" -> {
                    val isPro = call.argument<Boolean>("isPro") ?: false
                    result.success(setBrandIconVariant(isPro))
                }
                else -> result.notImplemented()
            }
        }
    }
}
