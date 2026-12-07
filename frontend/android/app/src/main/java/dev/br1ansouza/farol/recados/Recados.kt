package dev.br1ansouza.farol.recados

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequest
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import dev.br1ansouza.farol.MainActivity
import dev.br1ansouza.farol.R
import dev.br1ansouza.farol.acesso.Api
import dev.br1ansouza.farol.localizacao.Armazem
import org.json.JSONException
import org.json.JSONObject
import java.io.IOException
import java.util.concurrent.TimeUnit

/**
 * Recados curtos de outros aparelhos do grupo ("oi", "te amo", um emoji),
 * mostrados como notificação quando o app não está aberto.
 *
 * Sem serviço de push de terceiros: o aparelho pergunta ao servidor de tempos
 * em tempos e sempre que envia posições. Com o app fechado, um recado pode
 * levar até o intervalo da conferência para aparecer.
 */
object Recados {
    private const val CANAL = "recados"
    private const val TRABALHO = "conferencia_de_recados"
    private const val INTERVALO_MIN = 15L

    /** Liga a conferência periódica. Chamar de novo não duplica. */
    fun agendar(context: Context) {
        val pedido = PeriodicWorkRequest.Builder(Conferencia::class.java, INTERVALO_MIN, TimeUnit.MINUTES)
            .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
            .build()
        WorkManager.getInstance(context)
            .enqueueUniquePeriodicWork(TRABALHO, ExistingPeriodicWorkPolicy.KEEP, pedido)
    }

    fun cancelar(context: Context) {
        WorkManager.getInstance(context).cancelUniqueWork(TRABALHO)
        NotificationManagerCompat.from(context).cancelAll()
    }

    /**
     * Busca os recados pendentes e mostra cada um. Sem permissão de notificação
     * não busca nada: buscar marca como entregue, e o recado se perderia.
     */
    fun conferir(context: Context) {
        if (!Armazem(context).membro || !podeNotificar(context)) return

        val resposta = try {
            Api.assinada(context, "GET", "/api/mensagens/pendentes")
        } catch (_: IOException) {
            return
        }
        if (resposta.status != 200) return

        try {
            val recados = JSONObject(resposta.corpo).getJSONArray("mensagens")
            for (indice in 0 until recados.length()) {
                val recado = recados.getJSONObject(indice)
                mostrar(context, recado.getString("id"), recado.optString("de", "Farol"), recado.getString("texto"))
            }
        } catch (_: JSONException) {
            // Resposta fora do formato: não há o que mostrar.
        }
    }

    private fun podeNotificar(context: Context): Boolean =
        ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED

    @Suppress("MissingPermission")
    private fun mostrar(context: Context, id: String, de: String, texto: String) {
        context.getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(CANAL, context.getString(R.string.canal_recados), NotificationManager.IMPORTANCE_DEFAULT),
        )
        val abrir = PendingIntent.getActivity(
            context,
            0,
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val notificacao = NotificationCompat.Builder(context, CANAL)
            .setSmallIcon(R.drawable.ic_stat_farol)
            .setContentTitle(de)
            .setContentText(texto)
            .setStyle(NotificationCompat.BigTextStyle().bigText(texto))
            .setCategory(NotificationCompat.CATEGORY_MESSAGE)
            .setAutoCancel(true)
            .setContentIntent(abrir)
            .build()
        // Um recado por notificação: o identificador vem do próprio recado.
        NotificationManagerCompat.from(context).notify(id.hashCode(), notificacao)
    }

    class Conferencia(context: Context, parametros: WorkerParameters) : Worker(context, parametros) {
        override fun doWork(): Result {
            conferir(applicationContext)
            return Result.success()
        }
    }
}
