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
import dev.br1ansouza.farol.localizacao.Contador
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.io.IOException
import java.util.concurrent.TimeUnit

/**
 * Recados curtos de outros aparelhos do grupo ("oi", "te amo", um emoji),
 * mostrados como notificação quando o app não está aberto.
 *
 * Sem serviço de push de terceiros. Quem avisa na hora é o [ServicoDeRecados],
 * que mantém uma conexão aberta com o servidor. A conferência periódica fica
 * como rede de segurança, para o caso de o Android encerrar o serviço.
 */
object Recados {
    // Canal novo, de importância alta: o recado aparece na hora, por cima do que
    // estiver na tela. A importância de um canal já criado não pode ser mudada.
    private const val CANAL = "recados_na_hora"
    private const val CANAL_ANTIGO = "recados"

    // Avisos gerados pelo servidor ("chegou em Casa", "está com 9% de bateria") ficam
    // em um canal próprio, de importância normal: não sobem por cima da tela, e quem
    // não quiser recebê-los desliga só este canal nas configurações do Android.
    private const val CANAL_DE_AVISOS = "avisos_do_grupo"
    private const val TRABALHO = "conferencia_de_recados"
    private const val INTERVALO_MIN = 15L

    /**
     * Com o app aberto, quem recebe os recados buscados para mostrar na tela.
     * A notificação do Android aparece de qualquer jeito.
     */
    @Volatile
    var aoReceber: ((JSONArray) -> Unit)? = null

    /** Liga a escuta na hora e a conferência periódica. Chamar de novo não duplica. */
    fun agendar(context: Context) {
        criarCanal(context)
        val pedido = PeriodicWorkRequest.Builder(Conferencia::class.java, INTERVALO_MIN, TimeUnit.MINUTES)
            .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
            .build()
        WorkManager.getInstance(context)
            .enqueueUniquePeriodicWork(TRABALHO, ExistingPeriodicWorkPolicy.KEEP, pedido)
        ServicoDeRecados.ligar(context)
    }

    fun cancelar(context: Context) {
        ServicoDeRecados.desligar(context)
        WorkManager.getInstance(context).cancelUniqueWork(TRABALHO)
        NotificationManagerCompat.from(context).cancelAll()
    }

    /**
     * Busca os recados pendentes, mostra cada um como notificação e entrega a
     * lista a quem estiver com o app aberto. Sem permissão de notificação e sem
     * app aberto não busca nada: buscar marca como entregue, e o recado se perderia.
     *
     * Uma busca de cada vez: o aviso pode chegar por mais de um caminho ao mesmo tempo.
     */
    @Synchronized
    fun conferir(context: Context) {
        val ouvinte = aoReceber
        val notifica = podeNotificar(context)
        if (!Armazem(context).membro || (!notifica && ouvinte == null)) return

        val resposta = try {
            Api.assinada(context, "GET", "/api/mensagens/pendentes")
        } catch (_: IOException) {
            return
        }
        if (resposta.status != 200) return

        try {
            val recados = JSONObject(resposta.corpo).getJSONArray("mensagens")
            if (recados.length() == 0) return
            val armazem = Armazem(context)
            armazem.contar(Contador.RECADOS_BUSCADOS, recados.length())
            if (notifica) {
                for (indice in 0 until recados.length()) {
                    val recado = recados.getJSONObject(indice)
                    mostrar(
                        context,
                        recado.getString("id"),
                        recado.optString("de", "Farol"),
                        recado.getString("texto"),
                        recado.optBoolean("automatica", false),
                    )
                }
                armazem.contar(Contador.RECADOS_NOTIFICADOS, recados.length())
            }
            // A vibração de alarme, que passa pelo silencioso, é só para recado escrito por alguém.
            if (temRecadoDeAlguem(recados)) Vibracao.aoReceber(context)
            ouvinte?.invoke(recados)
        } catch (_: JSONException) {
            // Resposta fora do formato: não há o que mostrar.
        }
    }

    private fun temRecadoDeAlguem(recados: JSONArray): Boolean =
        (0 until recados.length()).any { !recados.getJSONObject(it).optBoolean("automatica", false) }

    private fun podeNotificar(context: Context): Boolean =
        ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED

    /**
     * O que decide se um recado buscado aparece na tela. O app sabe que pediu a
     * notificação; se ela apareceu depende destas configurações do Android.
     */
    fun situacao(context: Context): Map<String, Boolean> {
        criarCanal(context)
        val gerenciador = context.getSystemService(NotificationManager::class.java)
        val importancia = gerenciador.getNotificationChannel(CANAL)?.importance
        val filtro = gerenciador.currentInterruptionFilter
        return mapOf(
            "escutando" to ServicoDeRecados.escutando,
            "conectado" to ServicoDeRecados.conectado,
            "notificacoesLigadas" to NotificationManagerCompat.from(context).areNotificationsEnabled(),
            "categoriaDesligada" to (importancia == NotificationManager.IMPORTANCE_NONE),
            "popupLiberado" to (importancia != null && importancia >= NotificationManager.IMPORTANCE_HIGH),
            "naoPerturbe" to (
                filtro != NotificationManager.INTERRUPTION_FILTER_ALL &&
                    filtro != NotificationManager.INTERRUPTION_FILTER_UNKNOWN
                ),
        )
    }

    private fun criarCanal(context: Context) {
        val gerenciador = context.getSystemService(NotificationManager::class.java)
        gerenciador.deleteNotificationChannel(CANAL_ANTIGO)
        gerenciador.createNotificationChannel(
            NotificationChannel(CANAL, context.getString(R.string.canal_recados), NotificationManager.IMPORTANCE_HIGH),
        )
        gerenciador.createNotificationChannel(
            NotificationChannel(
                CANAL_DE_AVISOS,
                context.getString(R.string.canal_avisos),
                NotificationManager.IMPORTANCE_DEFAULT,
            ),
        )
    }

    @Suppress("MissingPermission")
    private fun mostrar(context: Context, id: String, de: String, texto: String, automatica: Boolean) {
        criarCanal(context)
        val abrir = PendingIntent.getActivity(
            context,
            0,
            Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE,
        )
        val notificacao = NotificationCompat.Builder(context, if (automatica) CANAL_DE_AVISOS else CANAL)
            .setSmallIcon(R.drawable.ic_stat_farol)
            .setContentTitle(de)
            .setContentText(texto)
            .setStyle(NotificationCompat.BigTextStyle().bigText(texto))
            .setCategory(if (automatica) NotificationCompat.CATEGORY_STATUS else NotificationCompat.CATEGORY_MESSAGE)
            .setPriority(if (automatica) NotificationCompat.PRIORITY_DEFAULT else NotificationCompat.PRIORITY_HIGH)
            .setDefaults(NotificationCompat.DEFAULT_ALL)
            .setAutoCancel(true)
            .setContentIntent(abrir)
            .build()
        // Um recado por notificação: o identificador vem do próprio recado.
        NotificationManagerCompat.from(context).notify(id.hashCode(), notificacao)
    }

    class Conferencia(context: Context, parametros: WorkerParameters) : Worker(context, parametros) {
        override fun doWork(): Result {
            // O Android pode ter encerrado a escuta na hora: sobe de novo, se ele deixar.
            if (Armazem(applicationContext).membro) ServicoDeRecados.ligar(applicationContext)
            // Com a conexão aberta o aviso chega por ela; perguntar de novo só gasta rede.
            if (!ServicoDeRecados.conectado) conferir(applicationContext)
            return Result.success()
        }
    }
}
