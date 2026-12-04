package ma.coach212.coach212

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FlutterFragmentActivity est requis par Health Connect (plugin health).
class MainActivity : FlutterFragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        launchTab = takeTab(intent)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Pont avec le widget d'écran d'accueil (lib/services/home_widget.dart).
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, HomeWidgetStore.CHANNEL)
        channel = ch
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "update" -> {
                    HomeWidgetStore.save(this, call.arguments as? Map<*, *> ?: emptyMap<String, Any>())
                    CoachWidgetProvider.refreshAll(this)
                    result.success(null)
                }
                "peekPendingWater" -> result.success(HomeWidgetStore.pendingWater(this))
                "ackPendingWater" -> {
                    HomeWidgetStore.ackPendingWater(this, call.arguments as? Map<*, *> ?: emptyMap<String, Any>())
                    CoachWidgetProvider.refreshAll(this)
                    result.success(null)
                }
                "takeLaunchTab" -> {
                    result.success(launchTab)
                    launchTab = null
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        channel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    // App déjà ouverte : le widget demande un onglet.
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val tab = takeTab(intent) ?: return
        val ch = channel
        if (ch == null) launchTab = tab else ch.invokeMethod("openTab", tab)
    }

    private fun takeTab(intent: Intent?): Int? {
        if (intent == null || !intent.hasExtra(EXTRA_TAB)) return null
        val tab = intent.getIntExtra(EXTRA_TAB, 0)
        intent.removeExtra(EXTRA_TAB) // pas rejoué si Android recrée l'écran
        return tab
    }

    companion object {
        const val EXTRA_TAB = "coach212_tab"

        /** Canal vers Flutter tant que l'app est ouverte (le widget prévient l'app d'un verre ajouté). */
        var channel: MethodChannel? = null

        /** Onglet demandé par le widget au lancement, lu par Flutter une fois prêt. */
        var launchTab: Int? = null
    }
}
