package com.trainharder.trainharder

import android.Manifest
import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var spotter: KeywordSpotter? = null
    private var pendingPermission: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        val sp = KeywordSpotter(applicationContext)
        spotter = sp

        EventChannel(messenger, "trainharder/keywords/events").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    sp.sink = events
                }

                override fun onCancel(arguments: Any?) {
                    sp.sink = null
                }
            }
        )

        MethodChannel(messenger, "trainharder/keywords").setMethodCallHandler { call, result ->
            when (call.method) {
                "requestPermission" -> {
                    if (hasMicPermission()) {
                        result.success(true)
                    } else {
                        pendingPermission?.success(false)
                        pendingPermission = result
                        requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), MIC_REQUEST)
                    }
                }
                "start" -> {
                    if (!hasMicPermission()) {
                        result.error("permission", "Microphone permission missing", null)
                    } else {
                        sp.start(
                            call.argument<String>("language") ?: "en",
                            (call.argument<Double>("gain") ?: 5.0).toFloat(),
                        )
                        result.success(null)
                    }
                }
                "setGain" -> {
                    sp.gain = (call.argument<Double>("gain") ?: 5.0).toFloat()
                    result.success(null)
                }
                "stop" -> {
                    sp.stop()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun hasMicPermission() =
        checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == MIC_REQUEST) {
            pendingPermission?.success(
                grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
            )
            pendingPermission = null
        }
    }

    override fun onDestroy() {
        spotter?.release()
        spotter = null
        super.onDestroy()
    }

    companion object {
        private const val MIC_REQUEST = 4711
    }
}
