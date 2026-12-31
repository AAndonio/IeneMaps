package it.ienemaps.app

import android.media.AudioManager
import android.media.ToneGenerator
import io.flutter.plugin.common.MethodChannel
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel

class MainActivity : FlutterActivity() {
    private var tone: ToneGenerator? = null
    private var gps: GpsStream? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "it.ienemaps.app/alerts")
            .setMethodCallHandler { call, result ->
                if (call.method != "beep") {
                    result.notImplemented()
                } else {
                    try {
                        if (tone == null) tone = ToneGenerator(AudioManager.STREAM_NOTIFICATION, 90)
                        tone?.startTone(ToneGenerator.TONE_PROP_BEEP2, 500)
                        result.success(null)
                    } catch (e: RuntimeException) {
                        result.error("audio", e.message, null)
                    }
                }
            }
        gps = GpsStream(applicationContext).also {
            EventChannel(flutterEngine.dartExecutor.binaryMessenger, "it.ienemaps.app/gps")
                .setStreamHandler(it)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        tone?.release()
        tone = null
        gps?.stop()
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
