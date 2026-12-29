package dev.br1ansouza.farol.localizacao

import android.annotation.SuppressLint
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.BatteryManager
import android.util.Log
import com.google.android.gms.location.ActivityRecognition
import com.google.android.gms.location.ActivityTransition
import com.google.android.gms.location.ActivityTransitionRequest
import com.google.android.gms.location.CurrentLocationRequest
import com.google.android.gms.location.DetectedActivity
import com.google.android.gms.location.Geofence
import com.google.android.gms.location.GeofencingRequest
import com.google.android.gms.location.LocationRequest
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.Priority
import java.util.concurrent.TimeUnit

/** Liga e desliga o que a máquina de estados pede. Tudo aqui é idempotente. */
object Atuadores {
    const val ACAO_CERCA = "dev.br1ansouza.farol.CERCA"
    const val ACAO_ATIVIDADE = "dev.br1ansouza.farol.ATIVIDADE"
    const val ACAO_POSICOES = "dev.br1ansouza.farol.POSICOES"

    private const val ETIQUETA = "FarolLocalizacao"
    private const val ID_DA_CERCA = "parado"

    private val ATIVIDADES_OBSERVADAS = listOf(
        DetectedActivity.IN_VEHICLE,
        DetectedActivity.ON_BICYCLE,
        DetectedActivity.WALKING,
        DetectedActivity.RUNNING,
        DetectedActivity.STILL,
    )

    /**
     * Um efeito que falha não pode derrubar a fila de eventos nem impedir os
     * seguintes: a falha fica registrada no diagnóstico e a conferência periódica
     * tenta de novo.
     */
    fun aplicar(context: Context, efeito: Efeito, situacao: Situacao) {
        try {
            executar(context, efeito, situacao)
        } catch (erro: RuntimeException) {
            Armazem(context).contar(Contador.FALHAS_AO_ARMAR)
            // Só o tipo do efeito: o conteúdo pode trazer coordenada.
            Log.w(ETIQUETA, "Efeito ${efeito::class.simpleName} falhou", erro)
        }
    }

    private fun executar(context: Context, efeito: Efeito, situacao: Situacao) {
        when (efeito) {
            is Efeito.Coletar -> coletar(context, efeito.coleta)
            is Efeito.ArmarCerca -> armarCerca(context, efeito.cerca)
            Efeito.DesarmarCerca -> desarmarCerca(context)
            is Efeito.Gravar -> {
                Fila.de(context).inserir(efeito.amostra, efeito.estado, bateria(context))
                Armazem(context).contar(Contador.POSICOES_GRAVADAS)
                if (efeito.estado == Estado.PARADO) {
                    Remessa.agendarBatimento(context)
                } else {
                    Remessa.pedir(context, intervaloDoLote(situacao.coleta))
                }
            }
            Efeito.EnviarAgora -> Remessa.pedir(context)
            Efeito.LerComGps -> lerComGps(context)
        }
    }

    /**
     * Religa tudo a partir do que está salvo: depois de reiniciar, atualizar o
     * app, ativar, abrir o app e a cada conferência periódica. O Android pode
     * derrubar a cerca e o reconhecimento de atividade sem avisar.
     */
    fun rearmar(context: Context, situacao: Situacao) {
        Vigia.agendar(context)
        observarAtividade(context)
        situacao.cerca?.let { armarCerca(context, it) }
        coletar(context, situacao.coleta)
    }

    fun desligarTudo(context: Context) {
        val cliente = LocationServices.getFusedLocationProviderClient(context)
        desarmarCerca(context)
        ServicoDePercurso.parar(context)
        cliente.removeLocationUpdates(intencao(context, ACAO_POSICOES))
        ActivityRecognition.getClient(context).removeActivityTransitionUpdates(intencao(context, ACAO_ATIVIDADE))
        Vigia.cancelar(context)
        Remessa.cancelar(context)
    }

    fun bateria(context: Context): Int? =
        context.getSystemService(BatteryManager::class.java)
            .getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
            .takeIf { it in 0..100 }

    @SuppressLint("MissingPermission")
    private fun coletar(context: Context, coleta: Coleta) {
        val cliente = LocationServices.getFusedLocationProviderClient(context)

        if (coleta != Coleta.ALTA_PRECISAO) ServicoDePercurso.parar(context)
        if (!Permissoes.segundoPlano(context)) {
            Armazem(context).contar(Contador.FALHAS_AO_ARMAR)
            return
        }

        when (coleta) {
            // Um pedido novo com a mesma intenção substitui o anterior.
            Coleta.BATIMENTO -> cliente.requestLocationUpdates(pedidoPassivo(), intencao(context, ACAO_POSICOES))
            Coleta.BALANCEADA -> cliente.requestLocationUpdates(pedidoBalanceado(), intencao(context, ACAO_POSICOES))
            // O serviço, quando sobe, assume a coleta e retira o pedido por intenção.
            Coleta.ALTA_PRECISAO -> if (!ServicoDePercurso.subir(context)) coletarSemServico(context)
        }
    }

    /**
     * O Android recusou o serviço em primeiro plano (app em segundo plano, fora das
     * exceções). O mesmo pedido de GPS segue pelo receptor de eventos: sem a
     * notificação de percurso, mas sem deixar o percurso sem leitura.
     */
    @SuppressLint("MissingPermission")
    fun coletarSemServico(context: Context) {
        Armazem(context).contar(Contador.SERVICO_RECUSADO)
        if (!Permissoes.segundoPlano(context)) return
        LocationServices.getFusedLocationProviderClient(context)
            .requestLocationUpdates(pedidoDeAltaPrecisao(), intencao(context, ACAO_POSICOES))
    }

    /** O serviço de percurso está recebendo as leituras: o pedido por intenção duplicaria cada uma. */
    fun entregarAoServico(context: Context) {
        LocationServices.getFusedLocationProviderClient(context)
            .removeLocationUpdates(intencao(context, ACAO_POSICOES))
    }

    /**
     * Parado, o app não pede leitura nenhuma por conta própria: aproveita, sem
     * gastar nada, as que outro app pedir. A leitura periódica vem da conferência.
     */
    private fun pedidoPassivo(): LocationRequest =
        LocationRequest.Builder(Priority.PRIORITY_PASSIVE, TimeUnit.MINUTES.toMillis(5))
            .setMinUpdateIntervalMillis(TimeUnit.MINUTES.toMillis(5))
            .build()

    // Sem distância mínima: parado, as leituras precisam continuar chegando para a
    // máquina de estados perceber que o aparelho parou e armar a cerca de novo.
    private fun pedidoBalanceado(): LocationRequest =
        LocationRequest.Builder(Priority.PRIORITY_BALANCED_POWER_ACCURACY, TimeUnit.MINUTES.toMillis(2))
            .setMinUpdateIntervalMillis(TimeUnit.MINUTES.toMillis(1))
            .build()

    fun pedidoDeAltaPrecisao(): LocationRequest =
        LocationRequest.Builder(Priority.PRIORITY_HIGH_ACCURACY, 5_000)
            .setMinUpdateIntervalMillis(3_000)
            .setMaxUpdateDelayMillis(15_000)
            .build()

    @SuppressLint("MissingPermission")
    private fun armarCerca(context: Context, cerca: Cerca) {
        if (!Permissoes.segundoPlano(context)) {
            Armazem(context).contar(Contador.FALHAS_AO_ARMAR)
            return
        }
        val pedido = GeofencingRequest.Builder()
            // Sem gatilho inicial: quem arma a cerca já sabe que está dentro dela.
            .setInitialTrigger(0)
            .addGeofence(
                Geofence.Builder()
                    .setRequestId(ID_DA_CERCA)
                    .setCircularRegion(cerca.lat, cerca.lon, cerca.raioM)
                    .setExpirationDuration(Geofence.NEVER_EXPIRE)
                    .setTransitionTypes(Geofence.GEOFENCE_TRANSITION_EXIT)
                    .build(),
            )
            .build()

        LocationServices.getGeofencingClient(context)
            .addGeofences(pedido, intencao(context, ACAO_CERCA))
            .addOnSuccessListener { Armazem(context).contar(Contador.CERCAS_ARMADAS) }
            .addOnFailureListener { Armazem(context).contar(Contador.FALHAS_AO_ARMAR) }
    }

    private fun desarmarCerca(context: Context) {
        LocationServices.getGeofencingClient(context).removeGeofences(listOf(ID_DA_CERCA))
    }

    @SuppressLint("MissingPermission")
    private fun observarAtividade(context: Context) {
        if (!Permissoes.atividade(context)) {
            Armazem(context).contar(Contador.FALHAS_AO_ARMAR)
            return
        }
        val transicoes = ATIVIDADES_OBSERVADAS.map {
            ActivityTransition.Builder()
                .setActivityType(it)
                .setActivityTransition(ActivityTransition.ACTIVITY_TRANSITION_ENTER)
                .build()
        }
        ActivityRecognition.getClient(context)
            .requestActivityTransitionUpdates(ActivityTransitionRequest(transicoes), intencao(context, ACAO_ATIVIDADE))
            .addOnFailureListener { Armazem(context).contar(Contador.FALHAS_AO_ARMAR) }
    }

    /**
     * Uma leitura só, com GPS, quando a rede não consegue localizar. Leva segundos
     * e não mantém nada ligado depois.
     */
    @SuppressLint("MissingPermission")
    private fun lerComGps(context: Context) {
        if (!Permissoes.segundoPlano(context)) return
        val app = context.applicationContext
        val pedido = CurrentLocationRequest.Builder()
            .setPriority(Priority.PRIORITY_HIGH_ACCURACY)
            .setDurationMillis(TimeUnit.SECONDS.toMillis(20))
            .build()
        LocationServices.getFusedLocationProviderClient(app)
            .getCurrentLocation(pedido, null)
            .addOnSuccessListener { local ->
                if (local != null) Motor.receber(app, listOf(Evento.NovaPosicao(Motor.amostraDe(local))))
            }
    }

    // Em percurso o grupo acompanha quase ao vivo; andando, uma remessa por minuto basta.
    // Em movimento com bateria baixa, cada leitura é rara e segue na hora.
    private fun intervaloDoLote(coleta: Coleta): Long = when (coleta) {
        Coleta.ALTA_PRECISAO -> TimeUnit.SECONDS.toMillis(30)
        Coleta.BALANCEADA -> TimeUnit.MINUTES.toMillis(1)
        Coleta.BATIMENTO -> 0
    }

    /** Sobe a fila já, sem esperar o próximo lote. */
    fun enviarAgora(context: Context) = Remessa.pedir(context)

    // Mutável porque o Google Play Services preenche o resultado na intenção;
    // explícita (classe do próprio app) porque intenção mutável implícita é recusada.
    private fun intencao(context: Context, acao: String): PendingIntent =
        PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, ReceptorDeEventos::class.java).setAction(acao),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE,
        )
}
