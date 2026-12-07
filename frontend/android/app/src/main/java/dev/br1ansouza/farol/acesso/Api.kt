package dev.br1ansouza.farol.acesso

import android.content.Context
import android.content.pm.ApplicationInfo
import dev.br1ansouza.farol.localizacao.Armazem
import java.net.HttpURLConnection
import java.net.URI
import java.net.URISyntaxException
import java.net.URL
import java.security.MessageDigest

data class Resposta(val status: Int, val corpo: String)

/**
 * Toda conversa com o servidor passa por aqui, em código nativo: a interface
 * nunca segura a credencial e o serviço de localização usa o mesmo caminho.
 */
object Api {
    private const val LIMITE_DA_RESPOSTA = 1_000_000

    /**
     * Só esquema, host e porta. Usuário embutido (`https://nome-conhecido@outro.host`),
     * caminho, consulta e fragmento são recusados: serviriam para disfarçar o destino.
     * Fora do build de depuração, só https.
     */
    fun enderecoAceito(context: Context, url: String): Boolean {
        val depuravel = (context.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
        val endereco = try {
            URI(url)
        } catch (_: URISyntaxException) {
            return false
        }
        val esquemaAceito = endereco.scheme == "https" || (depuravel && endereco.scheme == "http")
        return esquemaAceito &&
            !endereco.host.isNullOrBlank() &&
            endereco.userInfo == null &&
            endereco.path.isNullOrEmpty() &&
            endereco.query == null &&
            endereco.fragment == null
    }

    /** Requisição assinada pelo aparelho. Exige que ele já tenha entrado em um grupo. */
    fun assinada(context: Context, metodo: String, caminho: String, corpo: String? = null): Resposta {
        val armazem = Armazem(context)
        val servidor = armazem.urlDoServidor ?: throw IllegalStateException("Aparelho fora de grupo.")
        val aparelho = armazem.idDoAparelho ?: throw IllegalStateException("Aparelho fora de grupo.")

        val quando = (System.currentTimeMillis() / 1000).toString()
        val texto = listOf(metodo, caminho, quando, sha256(corpo.orEmpty())).joinToString("\n")

        return enviar(
            servidor,
            metodo,
            caminho,
            corpo,
            mapOf(
                "x-farol-aparelho" to aparelho,
                "x-farol-quando" to quando,
                "x-farol-assinatura" to Credencial.assinar(texto),
            ),
        )
    }

    /** Baixa um arquivo binário (foto) com a assinatura do aparelho; nulo se o servidor não entregar. */
    fun bytesAssinados(context: Context, caminho: String): ByteArray? {
        val armazem = Armazem(context)
        val servidor = armazem.urlDoServidor ?: return null
        val aparelho = armazem.idDoAparelho ?: return null
        val quando = (System.currentTimeMillis() / 1000).toString()
        val texto = listOf("GET", caminho, quando, sha256("")).joinToString("\n")

        val conexao = URL(servidor + caminho).openConnection() as HttpURLConnection
        try {
            conexao.connectTimeout = 15_000
            conexao.readTimeout = 15_000
            conexao.instanceFollowRedirects = false
            conexao.setRequestProperty("x-farol-aparelho", aparelho)
            conexao.setRequestProperty("x-farol-quando", quando)
            conexao.setRequestProperty("x-farol-assinatura", Credencial.assinar(texto))
            if (conexao.responseCode != 200) return null
            return conexao.inputStream.use { it.readNBytes(LIMITE_DA_RESPOSTA) }
        } finally {
            conexao.disconnect()
        }
    }

    /**
     * Abre o fluxo que avisa de recado novo, assinado pelo aparelho. A resposta fica
     * aberta: quem chama lê linha a linha e fecha a conexão. Nulo fora de grupo.
     */
    fun fluxoAssinado(context: Context, caminho: String, esperaDeLeituraMs: Int): HttpURLConnection? {
        val armazem = Armazem(context)
        val servidor = armazem.urlDoServidor ?: return null
        val aparelho = armazem.idDoAparelho ?: return null
        val quando = (System.currentTimeMillis() / 1000).toString()
        val texto = listOf("GET", caminho, quando, sha256("")).joinToString("\n")

        return (URL(servidor + caminho).openConnection() as HttpURLConnection).apply {
            connectTimeout = 15_000
            readTimeout = esperaDeLeituraMs
            instanceFollowRedirects = false
            // Sem compressão: comprimido, o aviso poderia ficar retido até encher um bloco.
            setRequestProperty("accept-encoding", "identity")
            setRequestProperty("x-farol-aparelho", aparelho)
            setRequestProperty("x-farol-quando", quando)
            setRequestProperty("x-farol-assinatura", Credencial.assinar(texto))
        }
    }

    /** Só para criar grupo e entrar: quem ainda não tem credencial; para entrar, a chave do grupo vai no corpo. */
    fun aberta(servidor: String, caminho: String, corpo: String): Resposta =
        enviar(servidor, "POST", caminho, corpo, emptyMap())

    private fun enviar(
        servidor: String,
        metodo: String,
        caminho: String,
        corpo: String?,
        cabecalhos: Map<String, String>,
    ): Resposta {
        val conexao = URL(servidor + caminho).openConnection() as HttpURLConnection
        try {
            conexao.requestMethod = metodo
            conexao.connectTimeout = 15_000
            conexao.readTimeout = 15_000
            conexao.instanceFollowRedirects = false
            conexao.setRequestProperty("accept", "application/json")
            cabecalhos.forEach { (nome, valor) -> conexao.setRequestProperty(nome, valor) }
            if (metodo != "GET") {
                // Sempre JSON, mesmo sem corpo: o servidor recusa qualquer outro tipo.
                conexao.setRequestProperty("content-type", "application/json")
            }
            if (corpo != null) {
                conexao.doOutput = true
                conexao.outputStream.use { it.write(corpo.toByteArray()) }
            }
            val status = conexao.responseCode
            val fluxo = if (status in 200..299) conexao.inputStream else conexao.errorStream
            val texto = fluxo?.use { String(it.readNBytes(LIMITE_DA_RESPOSTA)) }.orEmpty()
            return Resposta(status, texto)
        } finally {
            conexao.disconnect()
        }
    }

    private fun sha256(texto: String): String =
        MessageDigest.getInstance("SHA-256").digest(texto.toByteArray()).joinToString("") { "%02x".format(it) }
}
