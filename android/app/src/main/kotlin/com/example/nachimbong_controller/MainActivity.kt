package com.example.nachimbong_controller

import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Material You: colores dinámicos del sistema (Android 12+).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "nachiglow/dynamic_color")
            .setMethodCallHandler { call, result ->
                if (call.method == "getAccent") {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        val color = getColor(android.R.color.system_accent1_200)
                        result.success(color)
                    } else {
                        result.success(null)
                    }
                } else {
                    result.notImplemented()
                }
            }
    }
}
