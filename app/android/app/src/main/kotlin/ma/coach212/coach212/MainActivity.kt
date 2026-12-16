package ma.coach212.coach212

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import com.ryanheise.audioservice.AudioServiceFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File

// FlutterFragmentActivity est requis par Health Connect (plugin health) ; sa variante audio_service
// partage le moteur Flutter avec le service du lecteur de musique (notification, écran verrouillé).
class MainActivity : AudioServiceFragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        launchTab = takeTab(intent)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Mise à jour hors Play Store (temporaire) : ouvre l'installeur Android sur l'APK téléchargé.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "coach212/app_update").setMethodCallHandler { call, result ->
            when (call.method) {
                "install" -> {
                    val path = call.argument<String>("path")
                    if (path == null) {
                        result.error("no_path", "Fichier manquant", null)
                    } else {
                        try {
                            result.success(installApk(File(path)))
                        } catch (e: Exception) {
                            result.error("install_failed", e.message, null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }

        // Podomètre pendant une activité suivie (lib/services/step_counter.dart).
        val steps = StepCounter(this)
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, StepCounter.EVENTS).setStreamHandler(steps)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, StepCounter.METHOD).setMethodCallHandler { call, result ->
            when (call.method) {
                "request" -> when {
                    !steps.available -> result.success(false)
                    Build.VERSION.SDK_INT < Build.VERSION_CODES.Q -> result.success(true)
                    ContextCompat.checkSelfPermission(this, Manifest.permission.ACTIVITY_RECOGNITION) == PackageManager.PERMISSION_GRANTED -> result.success(true)
                    else -> {
                        pendingSteps?.success(false)
                        pendingSteps = result
                        ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.ACTIVITY_RECOGNITION), StepCounter.REQUEST_CODE)
                    }
                }
                else -> result.notImplemented()
            }
        }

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
        // Le moteur Flutter survit à l'écran (lecteur de musique) : si l'app tourne déjà,
        // l'onglet demandé par le widget lui est envoyé directement.
        launchTab?.let { ch.invokeMethod("openTab", it) }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == StepCounter.REQUEST_CODE) {
            pendingSteps?.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            pendingSteps = null
        }
    }

    /** Réponse en attente de l'autorisation « Activité physique ». */
    private var pendingSteps: MethodChannel.Result? = null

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

    /** "permission" : l'utilisateur doit d'abord autoriser l'installation depuis Coach212. */
    private fun installApk(file: File): String {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !packageManager.canRequestPackageInstalls()) {
            val settings = Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName"))
            settings.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(settings)
            return "permission"
        }
        val uri = FileProvider.getUriForFile(this, "$packageName.update_provider", file)
        val intent = Intent(Intent.ACTION_VIEW)
        intent.setDataAndType(uri, "application/vnd.android.package-archive")
        intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        startActivity(intent)
        return "started"
    }

    companion object {
        const val EXTRA_TAB = "coach212_tab"

        /** Canal vers Flutter tant que l'app est ouverte (le widget prévient l'app d'un verre ajouté). */
        var channel: MethodChannel? = null

        /** Onglet demandé par le widget au lancement, lu par Flutter une fois prêt. */
        var launchTab: Int? = null
    }
}
