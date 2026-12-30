package it.leiene.leiene_maps

import android.content.Context
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.location.OnNmeaMessageListener
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import io.flutter.plugin.common.EventChannel

/**
 * Posizioni lette direttamente dal ricevitore GPS, senza servizi Google né rete.
 *
 * Android fornisce la quota sull'ellissoide; quella sul livello del mare arriva
 * dal sistema (Android 14+) o dai messaggi NMEA del ricevitore. Se mancano
 * entrambe, "msl" è assente e la correzione spetta al lato Dart.
 */
class GpsStream(context: Context) : EventChannel.StreamHandler {
    private val manager = context.getSystemService(Context.LOCATION_SERVICE) as LocationManager
    private var listener: LocationListener? = null
    private var nmeaAltitude: Double? = null
    private var nmeaTime = 0L

    private val nmea = OnNmeaMessageListener { message, _ ->
        // $GPGGA / $GNGGA: il campo 9 è la quota sul livello del mare.
        val f = message.split(",")
        if (f.size > 9 && f[0].endsWith("GGA")) {
            f[9].toDoubleOrNull()?.let {
                nmeaAltitude = it
                nmeaTime = SystemClock.elapsedRealtime()
            }
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        stop()
        // Tutti i metodi vanno definiti: prima di Android 11 sono obbligatori.
        val l = object : LocationListener {
            override fun onLocationChanged(location: Location) = events.success(toMap(location))
            override fun onProviderEnabled(provider: String) {}
            override fun onProviderDisabled(provider: String) {}
            @Deprecated("Usato solo dalle versioni vecchie di Android")
            override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}
        }
        try {
            manager.requestLocationUpdates(
                LocationManager.GPS_PROVIDER, 1000L, 0f, l, Looper.getMainLooper())
            listener = l
            manager.addNmeaListener(nmea, Handler(Looper.getMainLooper()))
        } catch (e: SecurityException) {
            events.error("denied", e.message, null)
        } catch (e: IllegalArgumentException) {
            events.error("unavailable", e.message, null)
        }
    }

    override fun onCancel(arguments: Any?) = stop()

    fun stop() {
        listener?.let {
            manager.removeUpdates(it)
            manager.removeNmeaListener(nmea)
        }
        listener = null
    }

    private fun toMap(l: Location): Map<String, Any?> {
        val msl = when {
            Build.VERSION.SDK_INT >= 34 && l.hasMslAltitude() -> l.mslAltitudeMeters
            SystemClock.elapsedRealtime() - nmeaTime < 5000 -> nmeaAltitude
            else -> null
        }
        return mapOf(
            "lat" to l.latitude,
            "lon" to l.longitude,
            "acc" to if (l.hasAccuracy()) l.accuracy.toDouble() else null,
            "speed" to if (l.hasSpeed()) l.speed.toDouble() else null,
            "bearing" to if (l.hasBearing()) l.bearing.toDouble() else null,
            "alt" to if (l.hasAltitude()) l.altitude else null,
            "msl" to msl,
            "time" to l.time,
        )
    }
}
