package com.minimeeting.mnr_flutter

import android.Manifest
import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "mmr/camera")
            .setMethodCallHandler { call, result ->
                when {
                    call.method != "request" -> result.notImplemented()
                    checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED ->
                        result.success(true)
                    pending != null -> result.success(false)
                    else -> {
                        pending = result
                        requestPermissions(arrayOf(Manifest.permission.CAMERA), 804)
                    }
                }
            }
    }

    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(code, permissions, results)
        if (code == 804) {
            pending?.success(results.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            pending = null
        }
    }
}
