package dev.br1ansouza.farol.resumo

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
import java.net.HttpURLConnection
import java.net.URLEncoder
import java.time.DayOfWeek
import java.time.Duration
import java.time.Instant
import java.time.LocalTime
import java.time.ZonedDateTime
import java.time.temporal.TemporalAdjusters
import java.util.Locale
import java.util.concurrent.TimeUnit

/** Quanto um aparelho rodou em um percurso da semana. */
data class Viagem(val aparelhoId: String, val metros: Double)

/**
 * Uma vez por semana, no domingo à noite, uma notificação diz quanto a pessoa e
 * o grupo rodaram. Tocar nela abre o app, que pede o desbloqueio e mostra o
 * resumo completo.
 */
object ResumoDaSemana {
    /** Extra da intenção que abre o app: diz em que tela ele deve cair depois do desbloqueio. */
    const val EXTRA_ABRIR = "abrir"
    const val TELA = "resumo"

    private const val CANAL = "resumo_da_semana"
    private const val TRABALHO = "resumo_da_semana"
    private const val ID_DA_NOTIFICACAO = 7_001
    private const val DIAS = 7L
    private val HORA = LocalTime.of(19, 0)
    private val BRASIL = Locale.forLanguageTag("pt-BR")

    /** Marca o aviso semanal. Chamar de novo não duplica nem muda o dia já marcado. */
    fun agendar(context: Context) {
        criarCanal(context)
        val pedido = PeriodicWorkRequest.Builder(Aviso::class.java, DIAS, TimeUnit.DAYS)
            .setInitialDelay(ateODomingo(ZonedDateTime.now()).toMillis(), TimeUnit.MILLISECONDS)
            .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
            .build()
        WorkManager.getInstance(context)
            .enqueueUniquePeriodicWork(TRABALHO, ExistingPeriodicWorkPolicy.KEEP, pedido)
    }

    fun cancelar(context: Context) {
        WorkManager.getInstance(context).cancelUniqueWork(TRABALHO)
        NotificationManagerCompat.from(context).cancel(ID_DA_NOTIFICACAO)
    }

    /** Quanto falta para o próximo domingo às 19 h, na hora de quem usa o aparelho. */
    fun ateODomingo(agora: ZonedDateTime): Duration {
        val domingo = agora.with(TemporalAdjusters.nextOrSame(DayOfWeek.SUNDAY)).with(HORA)
        val proximo = if (domingo.isAfter(agora)) domingo else domingo.plusWeeks(1)
        return Duration.between(agora, proximo)
    }

    /**
     * O que a notificação diz. Nulo quando ninguém do grupo saiu do lugar na
     * semana: não há o que avisar.
     */
    fun texto(viagens: List<Viagem>, esteAparelho: String?): String? {
        if (viagens.isEmpty()) return null
        val doGrupo = viagens.sumOf { it.metros }
        val meus = viagens.filter { it.aparelhoId == esteAparelho }.sumOf { it.metros }
        val quantas = if (viagens.size == 1) "1 viagem" else "${viagens.size} viagens"

        return if (meus > 0) {
            "Você rodou ${distancia(meus)}. O grupo, ${distancia(doGrupo)} em $quantas."
        } else {
            "O grupo rodou ${distancia(doGrupo)} em $quantas."
        }
    }

    /** "850 m", "6,4 km", "182 km": uma casa decimal só abaixo de 100 km. */
    fun distancia(metros: Double): String = when {
        metros < 1_000 -> "${(metros / 10).toLong() * 10} m"
        metros < 100_000 -> String.format(BRASIL, "%.1f km", metros / 1_000)
        else -> String.format(BRASIL, "%.0f km", metros / 1_000)
    }

    /** Os percursos do grupo nos últimos sete dias; nulo se o servidor não respondeu direito. */
    internal fun buscar(context: Context): List<Viagem>? {
        val ate = Instant.now()
        val de = ate.minus(Duration.ofDays(DIAS))
        val caminho = "/api/percursos?de=${codificar(de)}&ate=${codificar(ate)}"

        val resposta = Api.assinada(context, "GET", caminho)
        if (resposta.status != HttpURLConnection.HTTP_OK) return null

        return try {
            val percursos = JSONObject(resposta.corpo).getJSONArray("percursos")
            List(percursos.length()) { indice ->
                val percurso = percursos.getJSONObject(indice)
                Viagem(percurso.getString("aparelho_id"), percurso.getDouble("distancia_m"))
            }
        } catch (_: JSONException) {
            null
        }
    }

    internal fun mostrar(context: Context, texto: String) {
        if (ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            return
        }
        criarCanal(context)

        val abrir = PendingIntent.getActivity(
            context,
            ID_DA_NOTIFICACAO,
            Intent(context, MainActivity::class.java)
                .putExtra(EXTRA_ABRIR, TELA)
                .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val notificacao = NotificationCompat.Builder(context, CANAL)
            .setSmallIcon(R.drawable.ic_stat_farol)
            .setContentTitle(context.getString(R.string.notificacao_resumo))
            .setContentText(texto)
            .setStyle(NotificationCompat.BigTextStyle().bigText(texto))
            .setContentIntent(abrir)
            .setAutoCancel(true)
            .setCategory(NotificationCompat.CATEGORY_RECOMMENDATION)
            .build()

        NotificationManagerCompat.from(context).notify(ID_DA_NOTIFICACAO, notificacao)
    }

    private fun codificar(instante: Instant) = URLEncoder.encode(instante.toString(), "UTF-8")

    private fun criarCanal(context: Context) {
        context.getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(
                CANAL,
                context.getString(R.string.canal_resumo),
                NotificationManager.IMPORTANCE_DEFAULT,
            ),
        )
    }

    /** Busca a semana e avisa. Sem rede ou com o servidor fora, tenta de novo mais tarde. */
    class Aviso(context: Context, parametros: WorkerParameters) : Worker(context, parametros) {
        override fun doWork(): Result {
            val armazem = Armazem(applicationContext)
            if (!armazem.membro) return Result.success()

            val viagens = try {
                buscar(applicationContext)
            } catch (_: IOException) {
                null
            } ?: return Result.retry()

            texto(viagens, armazem.idDoAparelho)?.let { mostrar(applicationContext, it) }
            return Result.success()
        }
    }
}
