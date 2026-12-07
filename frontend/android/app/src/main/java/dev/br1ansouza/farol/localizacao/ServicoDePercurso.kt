package dev.br1ansouza.farol.localizacao

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.IBinder
import android.os.Looper
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import com.google.android.gms.location.FusedLocationProviderClient
import com.google.android.gms.location.LocationCallback
import com.google.android.gms.location.LocationRequest
import com.google.android.gms.location.LocationResult
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.Priority
import dev.br1ansouza.farol.R

/**
 * Serviço em primeiro plano que existe só durante um percurso. É o único
 * lugar do app que liga GPS de alta precisão.
 */
class ServicoDePercurso : Service() {
    private lateinit var cliente: FusedLocationProviderClient

    private val aoReceber = object : LocationCallback() {
        override fun onLocationResult(resultado: LocationResult) {
            Motor.receber(this@ServicoDePercurso, resultado.locations.map { Evento.NovaPosicao(Motor.amostraDe(it)) })
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        cliente = LocationServices.getFusedLocationProviderClient(this)
    }

    @SuppressLint("MissingPermission")
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // Sem a permissão o Android derruba o app ao promover o serviço; melhor não subir.
        if (!Permissoes.segundoPlano(this)) {
            Armazem(this).contar(Contador.FALHAS_AO_ARMAR)
            stopSelf()
            return START_NOT_STICKY
        }

        ServiceCompat.startForeground(this, ID_DA_NOTIFICACAO, notificacao(), ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION)

        cliente.requestLocationUpdates(
            LocationRequest.Builder(Priority.PRIORITY_HIGH_ACCURACY, 5_000)
                .setMinUpdateIntervalMillis(3_000)
                .setMaxUpdateDelayMillis(15_000)
                .build(),
            aoReceber,
            Looper.getMainLooper(),
        )
        Armazem(this).contar(Contador.GPS_LIGADO)

        // Se o sistema matar o serviço no meio do percurso, ele volta sozinho.
        return START_STICKY
    }

    override fun onDestroy() {
        cliente.removeLocationUpdates(aoReceber)
        super.onDestroy()
    }

    private fun notificacao(): Notification {
        val gerenciador = getSystemService(NotificationManager::class.java)
        gerenciador.createNotificationChannel(
            NotificationChannel(CANAL, getString(R.string.canal_percurso), NotificationManager.IMPORTANCE_LOW).apply {
                setShowBadge(false)
            },
        )
        return NotificationCompat.Builder(this, CANAL)
            .setSmallIcon(R.drawable.ic_stat_farol)
            .setContentTitle(getString(R.string.notificacao_percurso))
            .setOngoing(true)
            .setSilent(true)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .build()
    }

    companion object {
        private const val CANAL = "percurso"
        private const val ID_DA_NOTIFICACAO = 1
    }
}
