package dev.br1ansouza.farol.localizacao

import android.content.Context
import androidx.work.Worker
import androidx.work.WorkerParameters
import dev.br1ansouza.farol.acesso.Api
import dev.br1ansouza.farol.acesso.Sessao
import dev.br1ansouza.farol.recados.Recados
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.net.HttpURLConnection
import java.time.Instant

/**
 * Envia a fila ao servidor em lotes. Roda fora da WebView: funciona com o app
 * fechado e a tela bloqueada.
 */
class Envio(context: Context, parametros: WorkerParameters) : Worker(context, parametros) {

    override fun doWork(): Result {
        val armazem = Armazem(applicationContext)
        // Fora de grupo não há para onde mandar; a fila fica guardada.
        if (!armazem.membro) return Result.success()

        val fila = Fila.de(applicationContext)
        while (true) {
            val lote = fila.proximas(TAMANHO_DO_LOTE)
            if (lote.isEmpty()) return Result.success()

            val status = try {
                Api.assinada(applicationContext, "POST", "/api/posicoes", corpo(lote)).status
            } catch (_: IOException) {
                armazem.contar(Contador.FALHAS_DE_ENVIO)
                return Result.retry()
            }

            when (status) {
                HttpURLConnection.HTTP_OK -> {
                    fila.remover(lote.map { it.id })
                    armazem.contar(Contador.POSICOES_ENVIADAS, lote.size)
                    // Já que a conexão está aberta, aproveita para buscar recados.
                    Recados.conferir(applicationContext)
                }
                // Servidor fora ou sobrecarregado: tenta de novo depois, com recuo.
                in 500..599, 429 -> {
                    armazem.contar(Contador.FALHAS_DE_ENVIO)
                    return Result.retry()
                }
                // O servidor não reconhece mais este aparelho: foi removido do grupo.
                // Para de coletar e apaga o que ainda não tinha subido.
                HttpURLConnection.HTTP_UNAUTHORIZED -> {
                    Sessao.encerrar(applicationContext)
                    return Result.failure()
                }
                // Formato recusado: repetir não resolve.
                else -> {
                    armazem.contar(Contador.FALHAS_DE_ENVIO)
                    return Result.failure()
                }
            }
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

    companion object {
        private const val TAMANHO_DO_LOTE = 200
    }
}
