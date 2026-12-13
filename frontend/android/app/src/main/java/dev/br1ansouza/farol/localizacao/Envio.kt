package dev.br1ansouza.farol.localizacao

import android.content.Context
import androidx.work.Worker
import androidx.work.WorkerParameters

/**
 * Reserva do envio: roda pelo agendador do Android, com rede disponível, quando
 * a tentativa direta de [Remessa] falhou ou o app não estava de pé. Funciona
 * com o app fechado e a tela bloqueada.
 */
class Envio(context: Context, parametros: WorkerParameters) : Worker(context, parametros) {

    override fun doWork(): Result = when (Remessa.enviar(applicationContext)) {
        Remessa.Resultado.ENVIADA, Remessa.Resultado.VAZIA, Remessa.Resultado.FORA_DE_GRUPO -> Result.success()
        // Servidor fora ou rede que caiu no meio: tenta de novo depois, com recuo.
        Remessa.Resultado.FALHOU, Remessa.Resultado.SEM_REDE -> Result.retry()
        Remessa.Resultado.REMOVIDO -> Result.failure()
    }
}
