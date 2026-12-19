package com.indiapost.bpmhelper

import android.app.Activity
import android.content.Intent
import android.media.AudioManager
import android.media.ToneGenerator
import android.view.KeyEvent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val DEVICE_CHANNEL = "com.indiapost.bpmhelper/device"
        private const val VOLUME_CHANNEL = "com.indiapost.bpmhelper/volume_keys"
        private const val REQ_PICK_JSON = 4109
    }

    private var pendingPickResult: MethodChannel.Result? = null
    private var volumeSink: EventChannel.EventSink? = null
    private var captureVolumeKeys: Boolean = false
    private var toneGenerator: ToneGenerator? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, VOLUME_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    volumeSink = events
                }

                override fun onCancel(arguments: Any?) {
                    volumeSink = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, DEVICE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pickJsonFile" -> {
                        if (pendingPickResult != null) {
                            result.error("BUSY", "File picker already open", null)
                            return@setMethodCallHandler
                        }
                        pendingPickResult = result
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                            putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("application/json", "text/plain"))
                        }
                        @Suppress("DEPRECATION")
                        startActivityForResult(intent, REQ_PICK_JSON)
                    }

                    "setScreenBrightness" -> {
                        val value = call.argument<Double>("brightness")?.toFloat() ?: -1.0f
                        runOnUiThread {
                            val lp = window.attributes
                            lp.screenBrightness = if (value < 0f) -1.0f else value.coerceIn(0.05f, 1.0f)
                            window.attributes = lp
                        }
                        result.success(null)
                    }

                    "playTone" -> {
                        val kind = call.argument<String>("kind") ?: "ok"
                        try {
                            val tg = toneGenerator ?: ToneGenerator(AudioManager.STREAM_NOTIFICATION, 85).also {
                                toneGenerator = it
                            }
                            if (kind == "dup") {
                                tg.startTone(ToneGenerator.TONE_SUP_ERROR, 220)
                            } else {
                                tg.startTone(ToneGenerator.TONE_PROP_BEEP, 120)
                            }
                        } catch (_: Exception) {
                            // Ignore audio hardware failures gracefully.
                        }
                        result.success(null)
                    }

                    "setVolumeKeyCapture" -> {
                        captureVolumeKeys = call.argument<Boolean>("enabled") ?: false
                        result.success(null)
                    }

                    else -> result.notImplemented()
                }
            }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_PICK_JSON) {
            val callback = pendingPickResult ?: return
            pendingPickResult = null
            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                callback.success(null)
                return
            }
            try {
                val uri = data.data!!
                contentResolver.openInputStream(uri)?.use { stream ->
                    callback.success(stream.bufferedReader(Charsets.UTF_8).readText())
                } ?: callback.success(null)
            } catch (e: Exception) {
                callback.error("READ_FAILED", e.message ?: "Unable to read selected file", null)
            }
        }
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent?): Boolean {
        if (captureVolumeKeys && volumeSink != null) {
            when (keyCode) {
                KeyEvent.KEYCODE_VOLUME_UP -> {
                    volumeSink?.success("up")
                    return true
                }
                KeyEvent.KEYCODE_VOLUME_DOWN -> {
                    volumeSink?.success("down")
                    return true
                }
            }
        }
        return super.onKeyDown(keyCode, event)
    }

    override fun onDestroy() {
        toneGenerator?.release()
        toneGenerator = null
        super.onDestroy()
    }
}
