package dev.br1ansouza.farol.atualizacao

import android.content.Intent
import android.net.Uri
import android.provider.Settings
import androidx.core.content.FileProvider
import androidx.core.content.pm.PackageInfoCompat
import com.getcapacitor.JSObject
import com.getcapacitor.Plugin
import com.getcapacitor.PluginCall
import com.getcapacitor.PluginMethod
import com.getcapacitor.annotation.CapacitorPlugin
import org.json.JSONException
import org.json.JSONObject
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest

/**
 * Atualização pelo próprio app: confere a release contínua no GitHub, baixa o
 * APK, confere o hash e entrega ao instalador do Android. O Android só instala
 * por cima se a assinatura for a mesma do app instalado.
 */
@CapacitorPlugin(name = "FarolAtualizacao")
class FarolAtualizacaoPlugin : Plugin() {

    @PluginMethod
    fun verificar(call: PluginCall) {
        val instalada = versaoInstalada()
        val publicada = try {
            JSONObject(String(baixar("$RELEASE/version.json", LIMITE_DO_MANIFESTO)))
        } catch (_: IOException) {
            call.reject("Sem conexão para procurar atualização.", "SEM_CONEXAO")
            return
        } catch (_: JSONException) {
            call.reject("Não foi possível ler a versão publicada.", "INVALIDO")
            return
        }

        val codigo = publicada.optLong("versionCode", 0)
        call.resolve(
            JSObject().apply {
                put("versaoInstalada", instalada.second)
                put("versaoPublicada", publicada.optString("versionName"))
                put("publicadaEm", publicada.optString("publishedAt"))
                put("disponivel", codigo > instalada.first)
            },
        )
    }

    @PluginMethod
    fun versao(call: PluginCall) {
        call.resolve(JSObject().put("versaoInstalada", versaoInstalada().second))
    }

    @PluginMethod
    fun baixarEInstalar(call: PluginCall) {
        // O Android exige que a pessoa autorize este app a instalar pacotes, uma vez.
        if (!context.packageManager.canRequestPackageInstalls()) {
            activity.startActivity(
                Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:${context.packageName}")),
            )
            call.reject("Autorize o Farol a instalar atualizações e toque de novo.", "SEM_PERMISSAO")
            return
        }

        val arquivo = File(File(context.cacheDir, "atualizacao").apply { mkdirs() }, "Farol.apk")
        try {
            val esperado = JSONObject(String(baixar("$RELEASE/version.json", LIMITE_DO_MANIFESTO))).getString("sha256")
            val obtido = baixarPara("$RELEASE/Farol.apk", arquivo)
            if (!obtido.equals(esperado, ignoreCase = true)) {
                arquivo.delete()
                call.reject("O arquivo baixado não confere com o publicado.", "INVALIDO")
                return
            }
        } catch (_: IOException) {
            arquivo.delete()
            call.reject("Sem conexão para baixar a atualização.", "SEM_CONEXAO")
            return
        } catch (_: JSONException) {
            call.reject("Não foi possível ler a versão publicada.", "INVALIDO")
            return
        }

        val endereco = FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", arquivo)
        activity.startActivity(
            Intent(Intent.ACTION_VIEW)
                .setDataAndType(endereco, "application/vnd.android.package-archive")
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK),
        )
        call.resolve()
    }

    private fun versaoInstalada(): Pair<Long, String> {
        val pacote = context.packageManager.getPackageInfo(context.packageName, 0)
        return PackageInfoCompat.getLongVersionCode(pacote) to (pacote.versionName ?: "")
    }

    private fun abrir(endereco: String): HttpURLConnection =
        (URL(endereco).openConnection() as HttpURLConnection).apply {
            connectTimeout = 15_000
            readTimeout = 30_000
            // O GitHub redireciona o download da release para o armazenamento dele.
            instanceFollowRedirects = true
            if (responseCode != 200) {
                disconnect()
                throw IOException("resposta $responseCode")
            }
        }

    private fun baixar(endereco: String, limite: Int): ByteArray {
        val conexao = abrir(endereco)
        try {
            return conexao.inputStream.use { it.readNBytes(limite) }
        } finally {
            conexao.disconnect()
        }
    }

    /** Grava o download em disco e devolve o SHA-256 do que foi gravado. */
    private fun baixarPara(endereco: String, destino: File): String {
        val conexao = abrir(endereco)
        val hash = MessageDigest.getInstance("SHA-256")
        try {
            conexao.inputStream.use { entrada ->
                destino.outputStream().use { saida ->
                    val bloco = ByteArray(64 * 1024)
                    var total = 0L
                    while (true) {
                        val lidos = entrada.read(bloco)
                        if (lidos < 0) break
                        total += lidos
                        if (total > LIMITE_DO_APK) throw IOException("arquivo grande demais")
                        hash.update(bloco, 0, lidos)
                        saida.write(bloco, 0, lidos)
                    }
                }
            }
        } finally {
            conexao.disconnect()
        }
        return hash.digest().joinToString("") { "%02x".format(it) }
    }

    companion object {
        private const val RELEASE = "https://github.com/br1ansouza/farol/releases/download/apk-latest"
        private const val LIMITE_DO_MANIFESTO = 10_000
        private const val LIMITE_DO_APK = 150L * 1024 * 1024
    }
}
