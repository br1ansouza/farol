package dev.br1ansouza.farol.localizacao

import android.content.Context
import androidx.work.Worker
import androidx.work.WorkerParameters
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.time.Instant

/**
 * Envia a fila ao servidor em lotes. Roda fora da WebView: funciona com o app
 * fechado e a tela bloqueada.
 */
class Envio(context: Context, parametros: WorkerParameters) : Worker(context, parametros) {

    override fun doWork(): Result {
        val armazem = Armazem(applicationContext)
        val url = armazem.urlDoServidor
        val token = armazem.tokenDeDesenvolvimento
        // Sem servidor configurado não há para onde mandar; a fila fica guardada.
        if (url == null || token == null) return Result.success()

        val fila = Fila.de(applicationContext)
        while (true) {
            val lote = fila.proximas(TAMANHO_DO_LOTE)
            if (lote.isEmpty()) return Result.success()

            val status = try {
                enviar(URL("$url/api/posicoes"), token, corpo(armazem.idDoAparelho, lote))
            } catch (_: IOException) {
                armazem.contar(Contador.FALHAS_DE_ENVIO)
                return Result.retry()
            }

            when (status) {
                HttpURLConnection.HTTP_OK -> {
                    fila.remover(lote.map { it.id })
                    armazem.contar(Contador.POSICOES_ENVIADAS, lote.size)
                }
                // Servidor fora ou sobrecarregado: tenta de novo depois, com recuo.
                in 500..599, 429 -> {
                    armazem.contar(Contador.FALHAS_DE_ENVIO)
                    return Result.retry()
                }
                // Credencial ou formato recusados: repetir não resolve.
                else -> {
                    armazem.contar(Contador.FALHAS_DE_ENVIO)
                    return Result.failure()
                }
            }
        }
    }

    private fun enviar(url: URL, token: String, corpo: String): Int {
        val conexao = url.openConnection() as HttpURLConnection
        try {
            conexao.requestMethod = "POST"
            conexao.connectTimeout = 15_000
            conexao.readTimeout = 15_000
            conexao.doOutput = true
            conexao.setRequestProperty("content-type", "application/json")
            conexao.setRequestProperty("authorization", "Bearer $token")
            conexao.outputStream.use { it.write(corpo.toByteArray()) }
            return conexao.responseCode
        } finally {
            conexao.disconnect()
        }
    }

    private fun corpo(idDoAparelho: String, lote: List<PosicaoNaFila>): String {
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
        return JSONObject().put("aparelho_id", idDoAparelho).put("posicoes", posicoes).toString()
    }

    companion object {
        private const val TAMANHO_DO_LOTE = 200
    }
}
