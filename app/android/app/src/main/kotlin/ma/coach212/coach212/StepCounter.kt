package ma.coach212.coach212

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import io.flutter.plugin.common.EventChannel

/** Podomètre du téléphone (pas depuis le démarrage) envoyé à Flutter pendant une activité suivie. */
class StepCounter(context: Context) : EventChannel.StreamHandler, SensorEventListener {
    private val manager = context.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    private val sensor: Sensor? = manager.getDefaultSensor(Sensor.TYPE_STEP_COUNTER)
    private var sink: EventChannel.EventSink? = null

    val available: Boolean get() = sensor != null

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        sink = events
        val s = sensor
        if (s == null) {
            events?.error("no_sensor", "Pas de podomètre", null)
            return
        }
        manager.registerListener(this, s, SensorManager.SENSOR_DELAY_UI)
    }

    override fun onCancel(arguments: Any?) {
        manager.unregisterListener(this)
        sink = null
    }

    override fun onSensorChanged(event: SensorEvent) {
        sink?.success(event.values[0].toLong())
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}

    companion object {
        const val METHOD = "coach212/steps"
        const val EVENTS = "coach212/steps/events"
        const val REQUEST_CODE = 4212
    }
}
