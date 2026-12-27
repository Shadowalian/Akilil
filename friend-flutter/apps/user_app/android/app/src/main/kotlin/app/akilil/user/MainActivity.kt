package app.akilil.user

import android.app.PictureInPictureParams
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.os.Build
import android.util.Rational
import android.view.KeyEvent
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/** During a call: screen stays on, it is heard out loud (see CallAudio), and leaving the app shrinks the call to a small window. */
class MainActivity : FlutterFragmentActivity() {
    private var channel: MethodChannel? = null
    private var inCall = false
    private val audio by lazy { CallAudio(this) }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "akilil/call").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "inCall" -> {
                        inCall = call.arguments == true
                        if (inCall) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            audio.stop()
                        }
                        result.success(null)
                    }
                    // Repeated during a call: the web page may change the route too.
                    "voice" -> {
                        if (inCall) audio.start()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        val up = event.keyCode == KeyEvent.KEYCODE_VOLUME_UP
        if (up || event.keyCode == KeyEvent.KEYCODE_VOLUME_DOWN) {
            if (event.action == KeyEvent.ACTION_DOWN && audio.volume(up)) return true
            if (event.action == KeyEvent.ACTION_UP && audio.active) return true
        }
        return super.dispatchKeyEvent(event)
    }

    override fun onDestroy() {
        audio.stop()
        super.onDestroy()
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (!inCall || Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        if (!packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)) return
        try {
            enterPictureInPictureMode(
                PictureInPictureParams.Builder().setAspectRatio(Rational(3, 4)).build()
            )
        } catch (_: IllegalStateException) {
            // Turned off for this app in the phone's settings.
        }
    }

    override fun onPictureInPictureModeChanged(isFloating: Boolean, newConfig: Configuration) {
        super.onPictureInPictureModeChanged(isFloating, newConfig)
        channel?.invokeMethod("floating", isFloating)
    }
}
