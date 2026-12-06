package com.shmandel.app.core.fcm

import android.content.Context
import android.media.AudioAttributes
import android.os.Build
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

object RedRoomHaptics {

    @Volatile
    private var heartbeatJob: Job? = null

    @Volatile
    private var activeVibrator: Vibrator? = null

    private fun getVibrator(context: Context): Vibrator? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            context.getSystemService(VibratorManager::class.java)?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }
    }

    private fun vibrateEffect(context: Context, effect: VibrationEffect, isAlarm: Boolean) {
        val vibrator = getVibrator(context) ?: return
        if (!vibrator.hasVibrator()) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val attrs = VibrationAttributes.Builder()
                .setUsage(if (isAlarm) VibrationAttributes.USAGE_ALARM else VibrationAttributes.USAGE_TOUCH)
                .build()
            vibrator.vibrate(effect, attrs)
        } else {
            @Suppress("DEPRECATION")
            val audioAttrs = AudioAttributes.Builder()
                .setUsage(if (isAlarm) AudioAttributes.USAGE_NOTIFICATION_RINGTONE else AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
            @Suppress("DEPRECATION")
            vibrator.vibrate(effect, audioAttrs)
        }
    }

    /** ~5.2s escalating double-heartbeat waveform for incoming Red Room alerts. */
    fun playIncomingSpicyAlarm(context: Context) {
        val timings = longArrayOf(
            0L, 120L, 80L, 150L,
            450L, 130L, 75L, 170L,
            410L, 145L, 75L, 190L,
            370L, 160L, 70L, 210L,
            330L, 175L, 70L, 230L,
            290L, 190L, 65L, 250L,
            250L, 210L, 65L, 255L,
        )
        val amplitudes = intArrayOf(
            0, 95, 0, 125,
            0, 120, 0, 155,
            0, 145, 0, 185,
            0, 175, 0, 215,
            0, 205, 0, 240,
            0, 235, 0, 255,
            0, 250, 0, 255,
        )
        val effect = VibrationEffect.createWaveform(timings, amplitudes, -1)
        runCatching { vibrateEffect(context, effect, isAlarm = true) }
    }

    /** Crisp double-thump when toggling Red Room ON. */
    fun playTogglePulse(context: Context) {
        val effect = VibrationEffect.createWaveform(
            longArrayOf(0L, 45L, 65L, 75L),
            intArrayOf(0, 160, 0, 240),
            -1,
        )
        runCatching { vibrateEffect(context, effect, isAlarm = false) }
    }

    /** Repeating sensual lub-dub haptic loop while finger is held on a spicy photo. */
    fun startHoldHeartbeat(context: Context, scope: CoroutineScope) {
        stopHoldHeartbeat()
        val appContext = context.applicationContext
        activeVibrator = getVibrator(appContext)
        val effect = VibrationEffect.createWaveform(
            longArrayOf(0L, 65L, 95L, 90L),
            intArrayOf(0, 140, 0, 210),
            -1,
        )
        heartbeatJob = scope.launch {
            while (isActive) {
                runCatching { vibrateEffect(appContext, effect, isAlarm = false) }
                delay(860L)
            }
        }
    }

    fun stopHoldHeartbeat() {
        heartbeatJob?.cancel()
        heartbeatJob = null
        runCatching { activeVibrator?.cancel() }
    }
}
