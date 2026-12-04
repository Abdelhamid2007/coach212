package ma.coach212.coach212

import android.content.Context
import android.content.SharedPreferences
import org.json.JSONObject

/**
 * Ce que le widget affiche (envoyé par l'app) et les verres d'eau ajoutés depuis le widget
 * qui n'ont pas encore été enregistrés par l'app (jour AAAA-MM-JJ → ml).
 */
object HomeWidgetStore {
    const val CHANNEL = "ma.coach212/home_widget"
    private const val PREFS = "coach212_home_widget"
    private const val KEY_SNAPSHOT = "snapshot"
    private const val KEY_PENDING = "pending_water"

    private fun prefs(c: Context): SharedPreferences = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun save(c: Context, data: Map<*, *>) {
        val o = JSONObject()
        for ((k, v) in data) if (k != null) o.put(k.toString(), v)
        prefs(c).edit().putString(KEY_SNAPSHOT, o.toString()).apply()
    }

    fun snapshot(c: Context): JSONObject? =
        prefs(c).getString(KEY_SNAPSHOT, null)?.let { runCatching { JSONObject(it) }.getOrNull() }

    fun pendingWater(c: Context): Map<String, Int> {
        val o = prefs(c).getString(KEY_PENDING, null)?.let { runCatching { JSONObject(it) }.getOrNull() } ?: return emptyMap()
        val out = mutableMapOf<String, Int>()
        for (k in o.keys()) {
            val ml = o.optInt(k, 0)
            if (ml > 0) out[k] = ml
        }
        return out
    }

    private fun savePending(c: Context, map: Map<String, Int>) {
        val o = JSONObject()
        for ((k, v) in map) if (v > 0) o.put(k, v)
        prefs(c).edit().putString(KEY_PENDING, o.toString()).apply()
    }

    fun addWater(c: Context, date: String, ml: Int) {
        val map = pendingWater(c).toMutableMap()
        map[date] = (map[date] ?: 0) + ml
        savePending(c, map)
    }

    /** Retire les verres que l'app vient d'enregistrer (ceux ajoutés entre-temps restent). */
    fun ackPendingWater(c: Context, saved: Map<*, *>) {
        val map = pendingWater(c).toMutableMap()
        for ((k, v) in saved) {
            val key = k?.toString() ?: continue
            val ml = (v as? Number)?.toInt() ?: continue
            map[key] = (map[key] ?: 0) - ml
        }
        savePending(c, map)
    }
}
