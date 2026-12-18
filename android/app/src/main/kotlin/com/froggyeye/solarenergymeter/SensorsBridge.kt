package com.froggyeye.solarenergymeter

import android.content.Context
import android.hardware.GeomagneticField
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.SystemClock
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/**
 * Phone sensors for the solar estimate. Everything stays on the device:
 *  - orientation: the fused rotation vector (accelerometer + magnetometer +
 *    gyro) as a device->world rotation matrix, world = East-North-Up with
 *    MAGNETIC north (Dart adds the declination from [declination]);
 *  - brightness: the ambient light sensor, in lux. It sits next to the
 *    earpiece and faces out of the screen.
 * Sensors run only while Dart listens; no permission is needed for either.
 */
class SensorsBridge(context: Context, messenger: BinaryMessenger) {
    private val sensorManager = context.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    private val rotationSensor: Sensor? =
        sensorManager.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)
    private val lightSensor: Sensor? = sensorManager.getDefaultSensor(Sensor.TYPE_LIGHT)

    private val methods = MethodChannel(messenger, "$BASE/sensors")
    private val orientation = EventChannel(messenger, "$BASE/orientation")
    private val brightness = EventChannel(messenger, "$BASE/brightness")

    private var orientationListener: SensorEventListener? = null
    private var lightListener: SensorEventListener? = null

    init {
        methods.setMethodCallHandler { call, result ->
            when (call.method) {
                "capabilities" -> result.success(
                    mapOf(
                        "rotation" to (rotationSensor != null),
                        "light" to (lightSensor != null),
                        "lightMaxRange" to (lightSensor?.maximumRange?.toDouble() ?: 0.0),
                        "camera" to false,
                    ),
                )
                "declination" -> {
                    val lat = call.argument<Double>("lat")
                    val lon = call.argument<Double>("lon")
                    val alt = call.argument<Double>("alt") ?: 0.0
                    val time = call.argument<Number>("time")?.toLong() ?: System.currentTimeMillis()
                    if (lat == null || lon == null) {
                        result.error("bad_args", "lat and lon are required", null)
                    } else {
                        // Android's built-in World Magnetic Model.
                        val field = GeomagneticField(lat.toFloat(), lon.toFloat(), alt.toFloat(), time)
                        result.success(field.declination.toDouble())
                    }
                }
                else -> result.notImplemented()
            }
        }

        orientation.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                val sensor = rotationSensor
                if (sensor == null) {
                    events.error("unavailable", "No rotation vector sensor", null)
                    return
                }
                stopOrientation()
                val listener = object : SensorEventListener {
                    private val r = FloatArray(9)
                    private var accuracy = SensorManager.SENSOR_STATUS_ACCURACY_MEDIUM
                    private var lastSent = 0L

                    override fun onSensorChanged(event: SensorEvent) {
                        val now = SystemClock.elapsedRealtime()
                        if (now - lastSent < 60) return // ~15 Hz is plenty.
                        lastSent = now
                        SensorManager.getRotationMatrixFromVector(r, event.values)
                        // values[4] (API 18+) is the heading accuracy in
                        // radians; -1 when unknown.
                        var acc = accuracy
                        if (event.values.size > 4 && event.values[4] >= 0f) {
                            val deg = Math.toDegrees(event.values[4].toDouble())
                            acc = when {
                                deg <= 10 -> SensorManager.SENSOR_STATUS_ACCURACY_HIGH
                                deg <= 20 -> SensorManager.SENSOR_STATUS_ACCURACY_MEDIUM
                                deg <= 35 -> SensorManager.SENSOR_STATUS_ACCURACY_LOW
                                else -> SensorManager.SENSOR_STATUS_UNRELIABLE
                            }
                        }
                        events.success(
                            mapOf(
                                "m" to r.map { it.toDouble() },
                                // Gravity in device coordinates: R^T * (0,0,-1).
                                "g" to listOf(-r[6].toDouble(), -r[7].toDouble(), -r[8].toDouble()),
                                "frame" to "ENU",
                                "north" to "magnetic",
                                "accuracy" to acc.coerceIn(0, 3),
                            ),
                        )
                    }

                    override fun onAccuracyChanged(s: Sensor?, a: Int) {
                        accuracy = a
                    }
                }
                orientationListener = listener
                sensorManager.registerListener(listener, sensor, SensorManager.SENSOR_DELAY_UI)
            }

            override fun onCancel(arguments: Any?) = stopOrientation()
        })

        brightness.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                val sensor = lightSensor
                if (sensor == null) {
                    events.error("unavailable", "No ambient light sensor", null)
                    return
                }
                stopLight()
                val max = sensor.maximumRange.toDouble()
                val listener = object : SensorEventListener {
                    private var lastSent = 0L
                    override fun onSensorChanged(event: SensorEvent) {
                        val now = SystemClock.elapsedRealtime()
                        if (now - lastSent < 200) return
                        lastSent = now
                        events.success(
                            mapOf("kind" to "lux", "lux" to event.values[0].toDouble(), "max" to max),
                        )
                    }

                    override fun onAccuracyChanged(s: Sensor?, a: Int) {}
                }
                lightListener = listener
                sensorManager.registerListener(listener, sensor, SensorManager.SENSOR_DELAY_NORMAL)
            }

            override fun onCancel(arguments: Any?) = stopLight()
        })
    }

    private fun stopOrientation() {
        orientationListener?.let { sensorManager.unregisterListener(it) }
        orientationListener = null
    }

    private fun stopLight() {
        lightListener?.let { sensorManager.unregisterListener(it) }
        lightListener = null
    }

    fun dispose() {
        stopOrientation()
        stopLight()
        methods.setMethodCallHandler(null)
        orientation.setStreamHandler(null)
        brightness.setStreamHandler(null)
    }

    companion object {
        const val BASE = "com.froggyeye.solarenergymeter"
    }
}
