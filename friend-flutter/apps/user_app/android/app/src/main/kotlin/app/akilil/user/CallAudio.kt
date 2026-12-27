package app.akilil.user

import android.app.Activity
import android.content.Context
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import kotlin.math.ceil

/**
 * A call that is heard: through headphones when there are any, otherwise the
 * loudspeaker, and never at a volume so low that the other person seems silent.
 */
class CallAudio(private val activity: Activity) {
    private val audio = activity.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private var on = false
    val active get() = on

    private val plugged = object : AudioDeviceCallback() {
        override fun onAudioDevicesAdded(added: Array<out AudioDeviceInfo>?) = route()
        override fun onAudioDevicesRemoved(removed: Array<out AudioDeviceInfo>?) = route()
    }

    fun start() {
        if (!on) {
            on = true
            audio.mode = AudioManager.MODE_IN_COMMUNICATION
            // The volume buttons now change the call, not the music.
            activity.volumeControlStream = AudioManager.STREAM_VOICE_CALL
            VOICES.forEach(::audible)
            audio.registerAudioDeviceCallback(plugged, Handler(Looper.getMainLooper()))
        }
        route()
    }

    /** At least 60%: a call at zero volume looks exactly like a broken one. */
    private fun audible(stream: Int) {
        try {
            val enough = ceil(audio.getStreamMaxVolume(stream) * 0.6).toInt()
            if (audio.getStreamVolume(stream) < enough) audio.setStreamVolume(stream, enough, 0)
        } catch (_: SecurityException) {
            // Do Not Disturb is protecting the volume.
        }
    }

    /** The volume buttons. True when the call took them. */
    fun volume(up: Boolean): Boolean {
        if (!on) return false
        val step = if (up) AudioManager.ADJUST_RAISE else AudioManager.ADJUST_LOWER
        VOICES.forEachIndexed { i, stream ->
            try {
                audio.adjustStreamVolume(stream, step, if (i == 0) AudioManager.FLAG_SHOW_UI else 0)
            } catch (_: SecurityException) {
                // Do Not Disturb is protecting the volume.
            }
        }
        return true
    }

    fun stop() {
        if (!on) return
        on = false
        audio.unregisterAudioDeviceCallback(plugged)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            audio.clearCommunicationDevice()
        } else {
            @Suppress("DEPRECATION")
            audio.isSpeakerphoneOn = false
        }
        audio.mode = AudioManager.MODE_NORMAL
        activity.volumeControlStream = AudioManager.USE_DEFAULT_STREAM_TYPE
    }

    @Suppress("DEPRECATION")
    private fun route() {
        if (!on) return
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val devices = audio.availableCommunicationDevices
                val pick = devices.firstOrNull { it.type in HEADPHONES }
                    ?: devices.firstOrNull { it.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER }
                if (pick != null) audio.setCommunicationDevice(pick)
            } else {
                val headphones = audio.getDevices(AudioManager.GET_DEVICES_OUTPUTS).any { it.type in HEADPHONES }
                audio.isSpeakerphoneOn = !headphones
            }
        } catch (_: RuntimeException) {
            // The phone refused: it keeps the route it had.
        }
    }

    private companion object {
        /**
         * The call page plays voices as "media" on some phones and as "call" on
         * others, each with its own volume, so both are looked after together.
         */
        val VOICES = listOf(AudioManager.STREAM_VOICE_CALL, AudioManager.STREAM_MUSIC)

        val HEADPHONES = setOf(
            AudioDeviceInfo.TYPE_WIRED_HEADSET,
            AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
            AudioDeviceInfo.TYPE_USB_HEADSET,
            AudioDeviceInfo.TYPE_BLUETOOTH_SCO,
            26, // TYPE_BLE_HEADSET, from Android 12
            23, // TYPE_HEARING_AID, from Android 9
        )
    }
}
