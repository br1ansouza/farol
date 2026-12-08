package dev.br1ansouza.farol.localizacao

import android.Manifest
import android.annotation.SuppressLint
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import com.getcapacitor.JSArray
import com.getcapacitor.JSObject
import com.getcapacitor.Plugin
import com.getcapacitor.PluginCall
import com.getcapacitor.PluginMethod
import com.getcapacitor.annotation.CapacitorPlugin
import com.getcapacitor.annotation.Permission
import com.getcapacitor.annotation.PermissionCallback
import com.google.android.gms.location.CurrentLocationRequest
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.Priority
import dev.br1ansouza.farol.recados.Recados
import java.util.concurrent.TimeUnit

/**
 * Ponte entre a interface e a localização nativa. A interface só liga, desliga
 * e lê o diagnóstico; a coleta não depende dela.
 */
@CapacitorPlugin(
    name = "FarolLocalizacao",
    permissions = [
        Permission(
            alias = "localizacao",
            strings = [Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION],
        ),
        Permission(alias = "segundoPlano", strings = [Manifest.permission.ACCESS_BACKGROUND_LOCATION]),
        Permission(alias = "atividade", strings = [Manifest.permission.ACTIVITY_RECOGNITION]),
        Permission(alias = "notificacoes", strings = [Manifest.permission.POST_NOTIFICATIONS]),
    ],
)
class FarolLocalizacaoPlugin : Plugin() {
    private val depuravel: Boolean
        get() = (context.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0

    @PluginMethod
    fun diagnostico(call: PluginCall) {
        val armazem = Armazem(context)
        val situacao = armazem.situacao
        val fila = Fila.de(context)

        val ultimas = JSArray()
        // Sem coordenada: a WebView não precisa dela para o diagnóstico.
        for (posicao in fila.ultimas(10)) {
            ultimas.put(
                JSObject().apply {
                    put("emMs", posicao.amostra.emMs)
                    put("precisaoM", posicao.amostra.precisaoM.toDouble())
                    put("velocidadeMs", posicao.amostra.velocidadeMs?.toDouble() ?: JSObject.NULL)
                    put("estado", posicao.estado)
                },
            )
        }

        val contadores = JSObject()
        armazem.contadores().forEach { (chave, valor) -> contadores.put(chave, valor) }

        call.resolve(
            JSObject().apply {
                put("ativo", armazem.ativo)
                put("membro", armazem.membro)
                put("estado", situacao.estado.nome)
                put("coleta", situacao.coleta.name.lowercase())
                put("economia", situacao.economia)
                put("cercaArmada", situacao.cerca != null)
                put("fila", fila.tamanho())
                put("bateria", Atuadores.bateria(context) ?: JSObject.NULL)
                put("contadores", contadores)
                put("ultimas", ultimas)
                put("permissoes", permissoes())
                put("recados", JSObject().apply { Recados.situacao(context).forEach { (chave, valor) -> put(chave, valor) } })
                put("depuravel", depuravel)
            },
        )
    }

    @PluginMethod
    fun pedirPermissao(call: PluginCall) {
        val qual = call.getString("qual")
        if (qual !in listOf("localizacao", "segundoPlano", "atividade", "notificacoes")) {
            call.reject("Permissão desconhecida.")
            return
        }
        // O Android ignora o pedido de segundo plano feito antes da localização em uso.
        if (qual == "segundoPlano" && !Permissoes.localizacao(context)) {
            call.reject("Permita a localização antes de pedir o segundo plano.")
            return
        }
        requestPermissionForAlias(qual!!, call, "aoResponderPermissao")
    }

    @PermissionCallback
    private fun aoResponderPermissao(call: PluginCall) {
        call.resolve(permissoes())
    }

    @SuppressLint("BatteryLife")
    @PluginMethod
    fun pedirIsencaoDeBateria(call: PluginCall) {
        if (!Permissoes.isentoDeBateria(context)) {
            context.startActivity(
                Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:${context.packageName}"))
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            )
        }
        call.resolve()
    }

    /** Abre a tela do Android onde se desliga "pausar atividade do app se não for usado". */
    @PluginMethod
    fun pedirSemPausaPorDesuso(call: PluginCall) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R && !Permissoes.livreDePausaPorDesuso(context)) {
            context.startActivity(
                Intent(Intent.ACTION_AUTO_REVOKE_PERMISSIONS, Uri.parse("package:${context.packageName}"))
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            )
        }
        call.resolve()
    }

    @SuppressLint("MissingPermission")
    @PluginMethod
    fun ativar(call: PluginCall) {
        if (!Armazem(context).membro) {
            call.reject("Entre em um grupo antes de compartilhar a localização.")
            return
        }
        if (!Permissoes.segundoPlano(context) || !Permissoes.atividade(context)) {
            call.reject("Faltam permissões de localização em segundo plano ou de atividade física.")
            return
        }
        Motor.ativar(context)
        lerAgora()
        call.resolve()
    }

    // Com o app na tela, a própria posição se renova sozinha: quem olha o mapa espera
    // se ver nele, e no lugar certo. Fora da tela volta a valer só a coleta econômica.
    private val relogio = Handler(Looper.getMainLooper())
    private val renovar = object : Runnable {
        override fun run() {
            val armazem = Armazem(context)
            if (armazem.membro && armazem.ativo && Permissoes.segundoPlano(context)) lerAgora()
            relogio.postDelayed(this, INTERVALO_NA_TELA_MS)
        }
    }

    override fun handleOnResume() {
        super.handleOnResume()
        relogio.removeCallbacks(renovar)
        renovar.run()
    }

    override fun handleOnPause() {
        relogio.removeCallbacks(renovar)
        super.handleOnPause()
    }

    /**
     * Uma leitura só, precisa, e enviada na hora. Parado, o aparelho não coleta e o
     * lote demora: sem isto, quem acabou de ativar ficaria minutos "sem posição".
     * Leitura com menos de vinte segundos é reaproveitada, sem ligar o GPS de novo.
     */
    @SuppressLint("MissingPermission")
    private fun lerAgora() {
        val app = context.applicationContext
        val pedido = CurrentLocationRequest.Builder()
            .setPriority(Priority.PRIORITY_HIGH_ACCURACY)
            .setMaxUpdateAgeMillis(TimeUnit.SECONDS.toMillis(20))
            .setDurationMillis(TimeUnit.SECONDS.toMillis(30))
            .build()
        LocationServices.getFusedLocationProviderClient(app)
            .getCurrentLocation(pedido, null)
            .addOnSuccessListener { local ->
                if (local != null) {
                    Motor.receber(app, listOf(Evento.NovaPosicao(Motor.amostraDe(local)))) {
                        Atuadores.enviarAgora(app)
                    }
                }
            }
    }

    @PluginMethod
    fun desativar(call: PluginCall) {
        Motor.desativar(context)
        call.resolve()
    }

    /** Só em build de depuração: injeta um evento para testar sem sair de casa. */
    @PluginMethod
    fun simular(call: PluginCall) {
        if (!depuravel) {
            call.reject("Disponível só em build de depuração.")
            return
        }
        val agora = System.currentTimeMillis()
        val evento = when (call.getString("evento")) {
            "em_veiculo" -> Evento.MudouAtividade(Atividade.EM_VEICULO, agora)
            "a_pe" -> Evento.MudouAtividade(Atividade.A_PE, agora)
            "parado" -> Evento.MudouAtividade(Atividade.PARADO, agora)
            "saiu_da_cerca" -> Evento.SaiuDaCerca(agora)
            else -> {
                call.reject("Evento desconhecido.")
                return
            }
        }
        Motor.receber(context, listOf(evento)) { call.resolve() }
    }

    private fun permissoes() = JSObject().apply {
        put("localizacao", Permissoes.localizacao(context))
        put("segundoPlano", Permissoes.segundoPlano(context))
        put("atividade", Permissoes.atividade(context))
        put("notificacoes", getPermissionState("notificacoes").toString())
        put("isentoDeBateria", Permissoes.isentoDeBateria(context))
        put("livreDePausaPorDesuso", Permissoes.livreDePausaPorDesuso(context))
    }

    private companion object {
        val INTERVALO_NA_TELA_MS = TimeUnit.SECONDS.toMillis(30)
    }
}
