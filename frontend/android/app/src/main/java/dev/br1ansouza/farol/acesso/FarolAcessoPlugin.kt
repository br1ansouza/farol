package dev.br1ansouza.farol.acesso

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricManager.Authenticators.BIOMETRIC_WEAK
import androidx.biometric.BiometricManager.Authenticators.DEVICE_CREDENTIAL
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import com.getcapacitor.JSArray
import com.getcapacitor.JSObject
import com.getcapacitor.Plugin
import com.getcapacitor.PluginCall
import com.getcapacitor.PluginMethod
import com.getcapacitor.annotation.CapacitorPlugin
import dev.br1ansouza.farol.localizacao.Armazem
import dev.br1ansouza.farol.localizacao.Fila
import dev.br1ansouza.farol.recados.Recados
import dev.br1ansouza.farol.resumo.ResumoDaSemana
import dev.br1ansouza.farol.recados.Vibracao
import org.json.JSONException
import org.json.JSONObject
import java.io.File
import java.io.IOException

/**
 * Entrada no grupo e conversa com o servidor. A chave do grupo passa por aqui
 * uma vez e não é guardada; depois a identidade é a chave do aparelho.
 */
@CapacitorPlugin(name = "FarolAcesso")
class FarolAcessoPlugin : Plugin() {
    private var linkPendente: String? = null

    // A tela que uma notificação pediu para abrir, até a interface perguntar por ela.
    private var telaPendente: String? = null

    override fun load() {
        linkPendente = conviteDe(activity.intent)
        telaPendente = telaDe(activity.intent)
        // Recado buscado pelo código nativo também aparece na tela, se o app estiver aberto.
        Recados.aoReceber = { recados ->
            val mensagens = JSArray()
            for (indice in 0 until recados.length()) mensagens.put(recados.get(indice))
            notifyListeners("recados", JSObject().put("mensagens", mensagens))
        }
        if (Armazem(context).membro) {
            Recados.agendar(context)
            ResumoDaSemana.agendar(context)
        }
    }

    override fun handleOnDestroy() {
        Recados.aoReceber = null
        super.handleOnDestroy()
    }

    override fun handleOnNewIntent(intent: Intent) {
        telaDe(intent)?.let { tela ->
            telaPendente = tela
            notifyListeners("abrirTela", JSObject().put("tela", tela))
        }
        val link = conviteDe(intent) ?: return
        linkPendente = link
        notifyListeners("conviteAberto", JSObject().put("link", link))
    }

    @PluginMethod
    fun estado(call: PluginCall) {
        val armazem = Armazem(context)
        call.resolve(
            JSObject().apply {
                put("membro", armazem.membro)
                put("servidor", armazem.urlDoServidor ?: JSObject.NULL)
                put("nomeSugerido", nomeSugerido())
                put("convite", linkPendente ?: JSObject.NULL)
                put("abrir", telaPendente ?: JSObject.NULL)
            },
        )
        linkPendente = null
        telaPendente = null
    }

    @PluginMethod
    fun criarGrupo(call: PluginCall) {
        val servidor = servidorDe(call) ?: return
        val nomeDoGrupo = call.getString("nomeDoGrupo").orEmpty()
        val nomeDoAparelho = call.getString("nomeDoAparelho").orEmpty()

        val corpo = JSONObject()
            .put("nome", nomeDoGrupo)
            .put("aparelho", JSONObject().put("nome", nomeDoAparelho).put("chave_publica", Credencial.gerar()))

        concluirEntrada(call, servidor, "/api/grupos", corpo)
    }

    @PluginMethod
    fun entrar(call: PluginCall) {
        val servidor = servidorDe(call) ?: return
        val chave = call.getString("chave").orEmpty()
        val nomeDoAparelho = call.getString("nomeDoAparelho").orEmpty()

        val corpo = JSONObject()
            .put("chave", chave)
            .put("aparelho", JSONObject().put("nome", nomeDoAparelho).put("chave_publica", Credencial.gerar()))

        concluirEntrada(call, servidor, "/api/entrar", corpo)
    }

    /** Requisição assinada a um caminho da API. A interface nunca toca na credencial. */
    @PluginMethod
    fun requisitar(call: PluginCall) {
        val metodo = call.getString("metodo")
        val caminho = call.getString("caminho")
        if (metodo !in listOf("GET", "POST", "PUT", "DELETE") || caminho == null || !caminho.startsWith("/api/")) {
            call.reject("Requisição inválida.")
            return
        }
        if (!Armazem(context).membro) {
            call.reject("Este aparelho não está em um grupo.", "FORA_DE_GRUPO")
            return
        }

        val resposta = try {
            Api.assinada(context, metodo!!, caminho, call.getString("corpo"))
        } catch (_: IOException) {
            call.reject("Sem conexão com o servidor.", "SEM_CONEXAO")
            return
        }

        // O servidor não reconhece mais este aparelho: foi removido do grupo.
        if (resposta.status == 401) {
            Sessao.encerrar(context)
            call.reject("Este aparelho foi removido do grupo.", "REMOVIDO")
            return
        }
        call.resolve(JSObject().put("status", resposta.status).put("corpo", resposta.corpo))
    }

    /**
     * Busca os recados pendentes agora. Cada um vira notificação do Android e chega à
     * interface pelo evento "recados".
     */
    @PluginMethod
    fun conferirRecados(call: PluginCall) {
        Recados.conferir(context)
        call.resolve()
    }

    /** Toque curto que confirma, em quem enviou, que o recado saiu. */
    @PluginMethod
    fun vibrarAoEnviar(call: PluginCall) {
        Vibracao.aoEnviar(context)
        call.resolve()
    }

    /**
     * Baixa a foto de um aparelho do grupo e guarda em disco pelo hash do conteúdo:
     * cada foto é baixada uma vez só. Devolve o caminho do arquivo.
     */
    @PluginMethod
    fun foto(call: PluginCall) {
        val aparelho = call.getString("aparelhoId").orEmpty()
        val hash = call.getString("hash").orEmpty()
        val tamanho = call.getString("tamanho").orEmpty()
        val seguro = Regex("^[A-Za-z0-9_-]{1,64}$")
        if (!seguro.matches(aparelho) || !seguro.matches(hash) || tamanho !in listOf("pequena", "media")) {
            call.reject("Foto inválida.")
            return
        }

        val pasta = File(context.cacheDir, "fotos").apply { mkdirs() }
        val arquivo = File(pasta, "$aparelho-$hash-$tamanho.webp")
        if (!arquivo.exists()) {
            val bytes = try {
                Api.bytesAssinados(context, "/api/aparelhos/$aparelho/foto/$tamanho")
            } catch (_: IOException) {
                null
            }
            if (bytes == null) {
                call.reject("Foto indisponível.", "SEM_FOTO")
                return
            }
            // Fotos antigas do mesmo aparelho não servem mais.
            pasta.listFiles { f -> f.name.startsWith("$aparelho-") && f.name.endsWith("-$tamanho.webp") }
                ?.forEach { it.delete() }
            arquivo.writeBytes(bytes)
        }
        call.resolve(JSObject().put("caminho", arquivo.absolutePath))
    }

    /** Sai do grupo: avisa o servidor e apaga tudo do aparelho, mesmo sem conexão. */
    @PluginMethod
    fun sair(call: PluginCall) {
        val armazem = Armazem(context)
        val aparelho = armazem.idDoAparelho
        if (armazem.membro && aparelho != null) {
            try {
                Api.assinada(context, "DELETE", "/api/aparelhos/$aparelho")
            } catch (_: IOException) {
                call.reject("Sem conexão. Para sair do grupo o servidor precisa ser avisado.", "SEM_CONEXAO")
                return
            }
        }
        Sessao.encerrar(context)
        call.resolve()
    }

    @PluginMethod
    fun compartilhar(call: PluginCall) {
        val texto = call.getString("texto")
        if (texto.isNullOrBlank()) {
            call.reject("Nada para compartilhar.")
            return
        }
        val envio = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, texto)
        activity.startActivity(Intent.createChooser(envio, null))
        call.resolve()
    }

    /** Pede biometria ou o bloqueio de tela do aparelho antes de mostrar o app. */
    @PluginMethod
    fun desbloquear(call: PluginCall) {
        val autenticadores = BIOMETRIC_WEAK or DEVICE_CREDENTIAL
        if (BiometricManager.from(context).canAuthenticate(autenticadores) != BiometricManager.BIOMETRIC_SUCCESS) {
            // Aparelho sem bloqueio de tela: não há o que pedir.
            call.resolve(JSObject().put("liberado", true).put("semBloqueio", true))
            return
        }

        activity.runOnUiThread {
            val retorno = object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(resultado: BiometricPrompt.AuthenticationResult) {
                    call.resolve(JSObject().put("liberado", true).put("semBloqueio", false))
                }

                override fun onAuthenticationError(codigo: Int, mensagem: CharSequence) {
                    call.resolve(JSObject().put("liberado", false).put("semBloqueio", false))
                }
            }
            BiometricPrompt(activity, ContextCompat.getMainExecutor(context), retorno).authenticate(
                BiometricPrompt.PromptInfo.Builder()
                    .setTitle("Farol")
                    .setSubtitle("Confirme que é você")
                    .setAllowedAuthenticators(autenticadores)
                    .build(),
            )
        }
    }

    private fun concluirEntrada(call: PluginCall, servidor: String, caminho: String, corpo: JSONObject) {
        val resposta = try {
            Api.aberta(servidor, caminho, corpo.toString())
        } catch (_: IOException) {
            Credencial.apagar()
            call.reject("Sem conexão com o servidor.", "SEM_CONEXAO")
            return
        }

        if (resposta.status != 201) {
            Credencial.apagar()
            val (mensagem, codigo) = when (resposta.status) {
                429 -> "Muitas tentativas. Espere alguns minutos." to "MUITAS_TENTATIVAS"
                403 -> "Não foi possível entrar. Confira a chave e se o grupo está aceitando aparelhos." to "RECUSADO"
                else -> "Dados inválidos." to "INVALIDO"
            }
            call.reject(mensagem, codigo)
            return
        }

        try {
            val json = JSONObject(resposta.corpo)
            // Grupo novo começa sem nada na fila: o que sobrou de antes de entrar
            // foi registrado para outras pessoas, ou para ninguém.
            Fila.de(context).limpar()
            Armazem(context).apply {
                urlDoServidor = servidor
                idDoAparelho = json.getString("aparelho_id")
            }
            Recados.agendar(context)
            ResumoDaSemana.agendar(context)
            call.resolve(
                JSObject().apply {
                    // Só na criação: a chave do grupo aparece uma vez e não fica guardada.
                    put("chave", json.optString("chave").ifEmpty { null } ?: JSObject.NULL)
                    put("nomeDoGrupo", json.getJSONObject("grupo").getString("nome"))
                },
            )
        } catch (_: JSONException) {
            Credencial.apagar()
            call.reject("Resposta inesperada do servidor.", "INVALIDO")
        }
    }

    private fun servidorDe(call: PluginCall): String? {
        val servidor = call.getString("urlDoServidor")?.trim()?.trimEnd('/')
        if (servidor.isNullOrBlank() || !Api.enderecoAceito(context, servidor)) {
            call.reject("O endereço do servidor precisa começar com https://", "ENDERECO")
            return null
        }
        return servidor
    }

    /**
     * O convite chega pelo link do servidor (https://servidor/entrar#chave), que o Android
     * entrega direto ao app, ou por farol://entrar, vindo da página do convite. A interface
     * só tira a chave dele; o endereço do servidor nunca vem do convite.
     */
    // Só as telas que o próprio app sabe pedir: o extra não vira destino livre.
    private fun telaDe(intent: Intent?): String? =
        intent?.getStringExtra(ResumoDaSemana.EXTRA_ABRIR)?.takeIf { it == ResumoDaSemana.TELA }

    private fun conviteDe(intent: Intent?): String? {
        val dados: Uri = intent?.data ?: return null
        val doApp = dados.scheme == "farol" && dados.host == "entrar"
        val daPagina = dados.scheme == "https" && dados.path == "/entrar"
        return if (doApp || daPagina) dados.toString() else null
    }

    private fun nomeSugerido(): String =
        Settings.Global.getString(context.contentResolver, Settings.Global.DEVICE_NAME)?.takeIf { it.isNotBlank() }
            ?: Build.MODEL
}
