package it.leiene.leiene_maps

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel

class MainActivity : FlutterActivity() {
    private var gps: GpsStream? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        gps = GpsStream(applicationContext).also {
            EventChannel(flutterEngine.dartExecutor.binaryMessenger, "it.leiene.maps/gps")
                .setStreamHandler(it)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        gps?.stop()
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
