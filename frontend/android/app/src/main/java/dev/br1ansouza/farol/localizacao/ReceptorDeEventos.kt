package dev.br1ansouza.farol.localizacao

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.google.android.gms.location.ActivityTransitionResult
import com.google.android.gms.location.DetectedActivity
import com.google.android.gms.location.Geofence
import com.google.android.gms.location.GeofencingEvent
import com.google.android.gms.location.LocationResult
import dev.br1ansouza.farol.recados.Recados

/** Traduz o que o Android entrega em eventos da máquina de estados. */
class ReceptorDeEventos : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        val pendente = goAsync()

        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED -> {
                if (Armazem(context).membro) Recados.agendar(context)
                Motor.rearmar(context) { pendente.finish() }
            }

            else -> Motor.receber(context, eventosDe(intent)) { pendente.finish() }
        }
    }

    private fun eventosDe(intent: Intent): List<Evento> = when (intent.action) {
        Atuadores.ACAO_CERCA -> {
            val evento = GeofencingEvent.fromIntent(intent)
            if (evento != null && !evento.hasError() && evento.geofenceTransition == Geofence.GEOFENCE_TRANSITION_EXIT) {
                listOf(Evento.SaiuDaCerca(System.currentTimeMillis()))
            } else {
                emptyList()
            }
        }

        Atuadores.ACAO_ATIVIDADE ->
            ActivityTransitionResult.extractResult(intent)?.transitionEvents.orEmpty().mapNotNull { transicao ->
                atividadeDe(transicao.activityType)?.let { Evento.MudouAtividade(it, System.currentTimeMillis()) }
            }

        Atuadores.ACAO_POSICOES ->
            LocationResult.extractResult(intent)?.locations.orEmpty().map { Evento.NovaPosicao(Motor.amostraDe(it)) }

        else -> emptyList()
    }

    private fun atividadeDe(tipo: Int): Atividade? = when (tipo) {
        DetectedActivity.IN_VEHICLE, DetectedActivity.ON_BICYCLE -> Atividade.EM_VEICULO
        DetectedActivity.WALKING, DetectedActivity.RUNNING -> Atividade.A_PE
        DetectedActivity.STILL -> Atividade.PARADO
        else -> null
    }
}
