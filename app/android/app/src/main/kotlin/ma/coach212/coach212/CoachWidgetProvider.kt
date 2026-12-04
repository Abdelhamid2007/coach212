package ma.coach212.coach212

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

/**
 * Widget d'écran d'accueil : séance du jour, eau (avec « +1 verre ») et repas pris.
 * Les textes viennent de l'app (lib/core/home_widget.dart), déjà traduits.
 */
class CoachWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val views = build(context)
        for (id in ids) manager.updateAppWidget(id, views)
        scheduleMidnight(context)
    }

    override fun onDisabled(context: Context) {
        val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        am.cancel(actionIntent(context, ACTION_MIDNIGHT))
    }

    companion object {
        const val ACTION_ADD_GLASS = "ma.coach212.coach212.widget.ADD_GLASS"
        const val ACTION_MIDNIGHT = "ma.coach212.coach212.widget.MIDNIGHT"
        private const val GLASS_ML = 250

        fun today(): String = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())

        /** Redessine tous les widgets posés sur l'écran d'accueil. */
        fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, CoachWidgetProvider::class.java))
            if (ids.isEmpty()) return
            val views = build(context)
            for (id in ids) manager.updateAppWidget(id, views)
            scheduleMidnight(context)
        }

        /** « +1 verre » : noté sur le téléphone, puis enregistré par l'app (tout de suite si elle est ouverte). */
        fun addGlass(context: Context) {
            val snap = HomeWidgetStore.snapshot(context) ?: return
            if (!snap.optBoolean("signedIn", false)) return
            HomeWidgetStore.addWater(context, today(), GLASS_ML)
            refreshAll(context)
            MainActivity.channel?.invokeMethod("pendingWater", null)
        }

        private fun liters(ml: Int): String = String.format(Locale.US, "%.1f", ml / 1000.0).replace('.', ',')

        private fun build(context: Context): RemoteViews {
            val v = RemoteViews(context.packageName, R.layout.coach_widget)
            v.setOnClickPendingIntent(R.id.widget_root, openApp(context, 0))
            val snap = HomeWidgetStore.snapshot(context)
            val signedIn = snap?.optBoolean("signedIn", false) == true
            if (snap == null || !signedIn) {
                v.setTextViewText(R.id.widget_date, "")
                v.setTextViewText(
                    R.id.widget_message,
                    snap?.optString("labelSignedOut")?.takeIf { it.isNotEmpty() } ?: context.getString(R.string.widget_empty),
                )
                v.setViewVisibility(R.id.widget_message, View.VISIBLE)
                for (id in intArrayOf(R.id.row_workout, R.id.row_water, R.id.row_meals)) v.setViewVisibility(id, View.GONE)
                return v
            }
            val today = today()
            val fresh = snap.optString("date") == today
            val pending = HomeWidgetStore.pendingWater(context)[today] ?: 0
            val water = (if (fresh) snap.optInt("waterMl", 0) else 0) + pending
            val target = snap.optInt("waterTargetMl", 0)

            v.setTextViewText(R.id.widget_date, snap.optString("labelToday"))
            v.setViewVisibility(R.id.widget_message, View.GONE)
            v.setViewVisibility(R.id.row_workout, View.VISIBLE)
            v.setViewVisibility(R.id.row_water, View.VISIBLE)

            // Séance (passé minuit sans ouvrir l'app : on invite à l'ouvrir).
            if (fresh) {
                v.setTextViewText(R.id.workout_title, snap.optString("workoutTitle"))
                v.setTextViewText(R.id.workout_detail, snap.optString("workoutDetail"))
                v.setViewVisibility(R.id.workout_detail, View.VISIBLE)
            } else {
                v.setTextViewText(R.id.workout_title, snap.optString("labelStale"))
                v.setViewVisibility(R.id.workout_detail, View.GONE)
            }
            v.setOnClickPendingIntent(R.id.row_workout, openApp(context, if (fresh) 2 else 0))

            // Eau.
            v.setTextViewText(R.id.water_text, "${liters(water)} / ${liters(target)} L")
            v.setProgressBar(R.id.water_progress, 100, if (target <= 0) 0 else (water * 100 / target).coerceIn(0, 100), false)
            v.setTextViewText(R.id.add_glass, snap.optString("labelAddGlass").ifEmpty { context.getString(R.string.widget_add_glass) })
            v.setOnClickPendingIntent(R.id.add_glass, actionIntent(context, ACTION_ADD_GLASS))

            // Repas.
            if (fresh) {
                v.setViewVisibility(R.id.row_meals, View.VISIBLE)
                v.setTextViewText(R.id.meals_title, snap.optString("mealsTitle"))
                v.setTextViewText(R.id.meals_detail, snap.optString("mealsDetail"))
                v.setOnClickPendingIntent(R.id.row_meals, openApp(context, 1))
            } else {
                v.setViewVisibility(R.id.row_meals, View.GONE)
            }
            return v
        }

        private fun openApp(context: Context, tab: Int): PendingIntent {
            val i = Intent(context, MainActivity::class.java)
                .putExtra(MainActivity.EXTRA_TAB, tab)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            return PendingIntent.getActivity(context, 100 + tab, i, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        }

        private fun actionIntent(context: Context, action: String): PendingIntent {
            val i = Intent(context, WidgetActionReceiver::class.java).setAction(action)
            return PendingIntent.getBroadcast(context, action.hashCode(), i, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        }

        /** Redessin juste après minuit (sans réveiller le téléphone) pour passer au nouveau jour. */
        private fun scheduleMidnight(context: Context) {
            val c = Calendar.getInstance().apply {
                add(Calendar.DAY_OF_YEAR, 1)
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 1)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
            }
            val am = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            am.set(AlarmManager.RTC, c.timeInMillis, actionIntent(context, ACTION_MIDNIGHT))
        }
    }
}

/** Boutons du widget et passage à minuit (non exporté : seule l'app peut l'appeler). */
class WidgetActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            CoachWidgetProvider.ACTION_ADD_GLASS -> CoachWidgetProvider.addGlass(context)
            CoachWidgetProvider.ACTION_MIDNIGHT -> CoachWidgetProvider.refreshAll(context)
        }
    }
}
