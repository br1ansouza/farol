package dev.br1ansouza.farol.recados

import android.content.Context
import android.media.AudioAttributes
import android.os.Build
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager

/**
 * Vibração do recado: dois toques em quem recebe, um toque curto em quem envia.
 *
 * Pedida como alarme, e não como notificação, de propósito: assim o aparelho
 * vibra mesmo no silencioso, que é quando a notificação sozinha passaria batida.
 */
object Vibracao {
    private val AO_RECEBER = longArrayOf(0, 220, 140, 220)
    private val AO_ENVIAR = longArrayOf(0, 70)

    fun aoReceber(context: Context) = vibrar(context, AO_RECEBER)

    fun aoEnviar(context: Context) = vibrar(context, AO_ENVIAR)

    private fun vibrar(context: Context, padrao: LongArray) {
        try {
            val vibrador = vibradorDe(context) ?: return
            if (!vibrador.hasVibrator()) return
            val efeito = VibrationEffect.createWaveform(padrao, -1)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                vibrador.vibrate(efeito, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_ALARM))
            } else {
                @Suppress("DEPRECATION")
                vibrador.vibrate(efeito, AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).build())
            }
        } catch (_: RuntimeException) {
            // Aparelho sem motor de vibração ou que recusou: o recado segue sem ela.
        }
    }

    private fun vibradorDe(context: Context): Vibrator? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            context.getSystemService(VibratorManager::class.java)?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            context.getSystemService(Vibrator::class.java)
        }
}
