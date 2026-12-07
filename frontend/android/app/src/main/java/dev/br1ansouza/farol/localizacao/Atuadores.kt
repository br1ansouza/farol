package dev.br1ansouza.farol.localizacao

import android.annotation.SuppressLint
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.BatteryManager
import android.os.SystemClock
import androidx.core.content.ContextCompat
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequest
import androidx.work.WorkManager
import com.google.android.gms.location.ActivityRecognition
import com.google.android.gms.location.ActivityTransition
import com.google.android.gms.location.ActivityTransitionRequest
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

    private const val ID_DA_CERCA = "parado"
    private const val TRABALHO_DE_ENVIO = "envio_de_posicoes"

    @Volatile
    private var envioMarcadoPara = 0L

    private val ATIVIDADES_OBSERVADAS = listOf(
        DetectedActivity.IN_VEHICLE,
        DetectedActivity.ON_BICYCLE,
        DetectedActivity.WALKING,
        DetectedActivity.RUNNING,
        DetectedActivity.STILL,
    )

    fun aplicar(context: Context, efeito: Efeito, situacao: Situacao) {
        when (efeito) {
            is Efeito.Coletar -> coletar(context, efeito.coleta)
            is Efeito.ArmarCerca -> armarCerca(context, efeito.cerca)
            Efeito.DesarmarCerca -> desarmarCerca(context)
            is Efeito.Gravar -> {
                Fila.de(context).inserir(efeito.amostra, efeito.estado, bateria(context))
                Armazem(context).contar(Contador.POSICOES_GRAVADAS)
                agendarEnvio(context, atrasoDoLote(situacao.coleta), substituir = false)
            }
            Efeito.EnviarAgora -> agendarEnvio(context, 0, substituir = true)
        }
    }

    /** Religa tudo a partir do que está salvo: depois de reiniciar, atualizar o app ou ativar. */
    fun rearmar(context: Context, situacao: Situacao) {
        observarAtividade(context)
        situacao.cerca?.let { armarCerca(context, it) }
        coletar(context, situacao.coleta)
    }

    fun desligarTudo(context: Context) {
        desarmarCerca(context)
        context.stopService(Intent(context, ServicoDePercurso::class.java))
        LocationServices.getFusedLocationProviderClient(context)
            .removeLocationUpdates(intencao(context, ACAO_POSICOES))
        ActivityRecognition.getClient(context).removeActivityTransitionUpdates(intencao(context, ACAO_ATIVIDADE))
        WorkManager.getInstance(context).cancelUniqueWork(TRABALHO_DE_ENVIO)
    }

    fun bateria(context: Context): Int? =
        context.getSystemService(BatteryManager::class.java)
            .getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY)
            .takeIf { it in 0..100 }

    @SuppressLint("MissingPermission")
    private fun coletar(context: Context, coleta: Coleta) {
        val cliente = LocationServices.getFusedLocationProviderClient(context)
        val porIntencao = intencao(context, ACAO_POSICOES)

        if (coleta != Coleta.ALTA_PRECISAO) {
            context.stopService(Intent(context, ServicoDePercurso::class.java))
        }
        if (!Permissoes.segundoPlano(context)) {
            Armazem(context).contar(Contador.FALHAS_AO_ARMAR)
            return
        }

        when (coleta) {
            // Um pedido novo com a mesma intenção substitui o anterior.
            Coleta.BATIMENTO -> cliente.requestLocationUpdates(
                LocationRequest.Builder(Priority.PRIORITY_LOW_POWER, TimeUnit.MINUTES.toMillis(30))
                    .setMinUpdateIntervalMillis(TimeUnit.MINUTES.toMillis(15))
                    .setMaxUpdateDelayMillis(TimeUnit.MINUTES.toMillis(60))
                    .build(),
                porIntencao,
            )

            Coleta.BALANCEADA -> cliente.requestLocationUpdates(
                LocationRequest.Builder(Priority.PRIORITY_BALANCED_POWER_ACCURACY, TimeUnit.MINUTES.toMillis(2))
                    .setMinUpdateIntervalMillis(TimeUnit.MINUTES.toMillis(1))
                    .setMinUpdateDistanceMeters(25f)
                    .setMaxUpdateDelayMillis(TimeUnit.MINUTES.toMillis(4))
                    .build(),
                porIntencao,
            )

            Coleta.ALTA_PRECISAO -> {
                cliente.removeLocationUpdates(porIntencao)
                ContextCompat.startForegroundService(context, Intent(context, ServicoDePercurso::class.java))
            }
        }
    }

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

    // Em percurso o grupo acompanha quase ao vivo; parado, um lote de vez em quando basta.
    private fun atrasoDoLote(coleta: Coleta): Long = when (coleta) {
        Coleta.ALTA_PRECISAO -> 30
        Coleta.BALANCEADA -> TimeUnit.MINUTES.toSeconds(5)
        Coleta.BATIMENTO -> TimeUnit.MINUTES.toSeconds(15)
    }

    /** Sobe a fila já, sem esperar o próximo lote. */
    fun enviarAgora(context: Context) = agendarEnvio(context, 0, substituir = true)

    private fun agendarEnvio(context: Context, atrasoS: Long, substituir: Boolean) {
        // Em percurso chega uma posição a cada poucos segundos; com um envio já marcado
        // para antes, não há por que acordar o agendador de novo.
        val agora = SystemClock.elapsedRealtime()
        val alvo = agora + TimeUnit.SECONDS.toMillis(atrasoS)
        if (!substituir && envioMarcadoPara in agora..alvo) return
        envioMarcadoPara = alvo

        val pedido = OneTimeWorkRequest.Builder(Envio::class.java)
            .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
            .setInitialDelay(atrasoS, TimeUnit.SECONDS)
            .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 30, TimeUnit.SECONDS)
            .build()
        WorkManager.getInstance(context).enqueueUniqueWork(
            TRABALHO_DE_ENVIO,
            if (substituir) ExistingWorkPolicy.REPLACE else ExistingWorkPolicy.KEEP,
            pedido,
        )
    }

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
