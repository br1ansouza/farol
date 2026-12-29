package dev.br1ansouza.farol.localizacao

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.PowerManager
import android.os.SystemClock
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequest
import androidx.work.WorkManager
import dev.br1ansouza.farol.acesso.Api
import dev.br1ansouza.farol.acesso.Sessao
import dev.br1ansouza.farol.recados.Recados
import dev.br1ansouza.farol.recados.ServicoDeRecados
import dev.br1ansouza.farol.widget.Widgets
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.net.HttpURLConnection
import java.time.Instant
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Leva a fila de posições ao servidor.
 *
 * O envio sai do próprio processo do app, na hora em que há o que enviar. Um
 * trabalho agendado recua cada vez mais a cada falha: depois de alguns minutos
 * sem servidor ou com rede ruim, ele só tentava de novo vários minutos depois de
 * a rede voltar, e quem olhava o mapa via a pessoa parada no último lugar com
 * sinal. Aqui cada posição nova é uma chance de tentar, com espera curta e fixa.
 *
 * O trabalho agendado continua existindo como reserva: cobre a tentativa que
 * falhou quando não vem posição nova depois, e a volta da rede.
 */
object Remessa {
    enum class Resultado { ENVIADA, VAZIA, SEM_REDE, FALHOU, REMOVIDO, FORA_DE_GRUPO }

    const val TRABALHO = "envio_de_posicoes"

    private const val BATIMENTO = "envio_parado"
    private const val TAMANHO_DO_LOTE = 200
    private const val TRAVA_MS = 60_000L

    // Depois de uma falha a próxima tentativa espera um pouco, e nunca mais que o teto:
    // com o servidor fora, tentar a cada posição só gastaria rádio.
    private val ESPERA_DEPOIS_DE_FALHA_MS = longArrayOf(0, 30_000, 60_000)

    private val executor = Executors.newSingleThreadExecutor { tarefa -> Thread(tarefa, "farol-envio") }
    private val pedida = AtomicBoolean(false)
    private val denovo = AtomicBoolean(false)

    @Volatile
    private var ultimaTentativaEm = 0L

    @Volatile
    private var falhasSeguidas = 0

    /**
     * Pede o envio da fila, fora da linha de quem chama. `intervaloMinimoMs` junta
     * as posições em lotes: pedido que chega antes disso desde a última tentativa
     * não faz nada, e a próxima posição pede de novo.
     */
    fun pedir(context: Context, intervaloMinimoMs: Long = 0) {
        val app = context.applicationContext
        val espera = maxOf(
            intervaloMinimoMs,
            ESPERA_DEPOIS_DE_FALHA_MS[minOf(falhasSeguidas, ESPERA_DEPOIS_DE_FALHA_MS.lastIndex)],
        )
        // Cedo demais: se a última tentativa falhou, a reserva já está marcada para insistir.
        if (ultimaTentativaEm != 0L && SystemClock.elapsedRealtime() - ultimaTentativaEm < espera) return
        // Já há um envio em curso: ele repete ao terminar, para levar o que entrou depois.
        if (!pedida.compareAndSet(false, true)) {
            denovo.set(true)
            return
        }

        executor.execute {
            try {
                do {
                    denovo.set(false)
                    val resultado = acordado(app) { enviar(app) }
                    when (resultado) {
                        Resultado.FALHOU -> agendarReserva(app, atrasoS = 30)
                        // Sem rede não é falha do servidor: a reserva roda assim que a rede voltar.
                        Resultado.SEM_REDE -> agendarReserva(app, atrasoS = 0)
                        else -> Unit
                    }
                } while (denovo.get() && resultado == Resultado.ENVIADA)
            } finally {
                pedida.set(false)
            }
        }
    }

    /**
     * Envia a fila em lotes, na linha de quem chama, e diz o que aconteceu. Uma
     * remessa de cada vez: a tentativa direta e a reserva nunca mandam o mesmo lote.
     */
    @Synchronized
    fun enviar(context: Context): Resultado {
        ultimaTentativaEm = SystemClock.elapsedRealtime()
        val resultado = enviarFila(context.applicationContext)
        when (resultado) {
            Resultado.ENVIADA, Resultado.VAZIA -> falhasSeguidas = 0
            Resultado.FALHOU -> falhasSeguidas++
            else -> Unit
        }
        // O servidor acabou de responder e o aparelho está acordado: os widgets aproveitam.
        Widgets.aposRemessa(context.applicationContext, resultado)
        return resultado
    }

    private fun enviarFila(app: Context): Resultado {
        val armazem = Armazem(app)
        // Fora de grupo não há para onde mandar; a fila fica guardada.
        if (!armazem.membro) return Resultado.FORA_DE_GRUPO

        val fila = Fila.de(app)
        var enviou = false
        while (true) {
            val lote = fila.proximas(TAMANHO_DO_LOTE)
            if (lote.isEmpty()) break
            if (!temRede(app)) return Resultado.SEM_REDE

            val status = try {
                Api.assinada(app, "POST", "/api/posicoes", corpo(lote)).status
            } catch (_: IOException) {
                armazem.contar(Contador.FALHAS_DE_ENVIO)
                return Resultado.FALHOU
            }

            when (status) {
                HttpURLConnection.HTTP_OK -> {
                    fila.remover(lote.map { it.id })
                    armazem.contar(Contador.POSICOES_ENVIADAS, lote.size)
                    enviou = true
                }
                // O servidor não reconhece mais este aparelho: foi removido do grupo.
                // Para de coletar e apaga o que ainda não tinha subido.
                HttpURLConnection.HTTP_UNAUTHORIZED -> {
                    Sessao.encerrar(app)
                    return Resultado.REMOVIDO
                }
                // Servidor fora, sobrecarregado ou recusando este pedido (relógio do aparelho
                // fora do prazo, por exemplo): o lote fica na fila para a próxima tentativa.
                else -> {
                    armazem.contar(Contador.FALHAS_DE_ENVIO)
                    return Resultado.FALHOU
                }
            }
        }

        if (!enviou) return Resultado.VAZIA
        // Com a escuta de pé o recado chega por ela; sem ela, a conexão que acabou de
        // funcionar é aproveitada para buscar o que estiver esperando.
        if (!ServicoDeRecados.conectado) Recados.conferir(app)
        return Resultado.ENVIADA
    }

    /**
     * Trabalho agendado que tenta de novo sozinho, com a rede disponível. Pedir
     * outra vez substitui o anterior e zera o recuo dele.
     */
    private fun agendarReserva(app: Context, atrasoS: Long) {
        val pedido = OneTimeWorkRequest.Builder(Envio::class.java)
            .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
            .setInitialDelay(atrasoS, TimeUnit.SECONDS)
            .setBackoffCriteria(BackoffPolicy.LINEAR, 30, TimeUnit.SECONDS)
            .build()
        WorkManager.getInstance(app).enqueueUniqueWork(TRABALHO, ExistingWorkPolicy.REPLACE, pedido)
    }

    // Um trabalho separado para nunca adiar a recuperação de uma falha de rede.
    // KEEP preserva o primeiro horário mesmo que cheguem mais leituras.
    fun agendarBatimento(context: Context) {
        val pedido = OneTimeWorkRequest.Builder(Envio::class.java)
            .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
            .setInitialDelay(Batimento.esperaMs(System.currentTimeMillis()), TimeUnit.MILLISECONDS)
            .build()
        WorkManager.getInstance(context).enqueueUniqueWork(BATIMENTO, ExistingWorkPolicy.KEEP, pedido)
    }

    fun cancelar(context: Context) {
        WorkManager.getInstance(context).cancelUniqueWork(BATIMENTO)
        WorkManager.getInstance(context).cancelUniqueWork(TRABALHO)
    }

    private fun temRede(app: Context): Boolean {
        val conectividade = app.getSystemService(ConnectivityManager::class.java)
        val rede = conectividade.activeNetwork ?: return false
        return conectividade.getNetworkCapabilities(rede)
            ?.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) == true
    }

    /** Segura o processador acordado durante o envio: com a tela apagada ele dormiria no meio. */
    private fun <T> acordado(app: Context, bloco: () -> T): T {
        val trava = app.getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "farol:envio")
            .apply {
                setReferenceCounted(false)
                acquire(TRAVA_MS)
            }
        try {
            return bloco()
        } finally {
            trava.release()
        }
    }

    private fun corpo(lote: List<PosicaoNaFila>): String {
        val posicoes = JSONArray()
        for (posicao in lote) {
            val a = posicao.amostra
            posicoes.put(
                JSONObject().apply {
                    put("id", posicao.id)
                    put("registrada_em", Instant.ofEpochMilli(a.emMs).toString())
                    put("lat", a.lat)
                    put("lon", a.lon)
                    put("precisao_m", a.precisaoM.toDouble())
                    a.velocidadeMs?.let { put("velocidade_ms", it.toDouble()) }
                    a.rumoGraus?.let { put("rumo_graus", it.toDouble()) }
                    put("estado", posicao.estado)
                    posicao.bateria?.let { put("bateria", it) }
                },
            )
        }
        return JSONObject().put("posicoes", posicoes).toString()
    }
}
