package com.storyforge.storyforge_ai

import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.BatteryManager
import android.os.Build
import android.os.PowerManager
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// Golden Seed: tells the app the battery temperature, charge and the phone's
// own heat warning level, so film making can pause before the phone gets hot.
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "golden/device")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "status" -> {
                        try {
                            val i = applicationContext.registerReceiver(
                                null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
                            val tenths = i?.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, -1000) ?: -1000
                            val level = i?.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) ?: -1
                            val scale = i?.getIntExtra(BatteryManager.EXTRA_SCALE, 100) ?: 100
                            val plugged = (i?.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) ?: 0) != 0
                            var thermal = -1
                            if (Build.VERSION.SDK_INT >= 29) {
                                val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
                                thermal = pm.currentThermalStatus
                            }
                            result.success(
                                mapOf(
                                    "temp" to tenths / 10.0,
                                    "level" to (if (scale > 0 && level >= 0) level * 100 / scale else -1),
                                    "charging" to plugged,
                                    "thermal" to thermal,
                                )
                            )
                        } catch (e: Exception) {
                            result.error("status", e.message, null)
                        }
                    }
                    "keepAwake" -> {
                        val on = call.arguments == true
                        runOnUiThread {
                            if (on) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
