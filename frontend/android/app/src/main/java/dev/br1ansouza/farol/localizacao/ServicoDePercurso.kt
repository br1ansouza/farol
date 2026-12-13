package dev.br1ansouza.farol.localizacao

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.SystemClock
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import com.google.android.gms.location.FusedLocationProviderClient
import com.google.android.gms.location.LocationCallback
import com.google.android.gms.location.LocationResult
import com.google.android.gms.location.LocationServices
import dev.br1ansouza.farol.R

/**
 * Serviço em primeiro plano que existe só durante um percurso, e nos poucos
 * minutos depois de sair de um lugar em que se descobre se é percurso. É o único
 * lugar do app que mantém o GPS de alta precisão ligado.
 */
class ServicoDePercurso : Service() {
    private lateinit var cliente: FusedLocationProviderClient
    private val relogio = Handler(Looper.getMainLooper())

    private val aoReceber = object : LocationCallback() {
        override fun onLocationResult(resultado: LocationResult) {
            Motor.receber(this@ServicoDePercurso, resultado.locations.map { Evento.NovaPosicao(Motor.amostraDe(it)) })
        }
    }

    // Sem sinal de GPS (garagem, túnel) não chega leitura, e é a leitura que faz a
    // máquina de estados andar. O relógio avisa que o tempo passou mesmo assim.
    private val tique = object : Runnable {
        override fun run() {
            Motor.receber(this@ServicoDePercurso, listOf(Evento.Relogio(System.currentTimeMillis())))
            relogio.postDelayed(this, TIQUE_MS)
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

        try {
            ServiceCompat.startForeground(this, ID_DA_NOTIFICACAO, notificacao(), ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION)
        } catch (_: RuntimeException) {
            // O Android não deixou promover agora (app em segundo plano, fora das exceções,
            // ou serviço religado pelo sistema): o GPS segue pelo receptor de eventos.
            Atuadores.coletarSemServico(this)
            stopSelf()
            return START_NOT_STICKY
        }

        cliente.requestLocationUpdates(Atuadores.pedidoDeAltaPrecisao(), aoReceber, Looper.getMainLooper())
        Atuadores.entregarAoServico(this)
        if (!dePe) {
            dePe = true
            Armazem(this).contar(Contador.GPS_LIGADO)
            relogio.postDelayed(tique, TIQUE_MS)
        }

        // Se o sistema matar o serviço no meio do percurso, ele volta sozinho.
        return START_STICKY
    }

    override fun onDestroy() {
        dePe = false
        relogio.removeCallbacks(tique)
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
        private const val TIQUE_MS = 60_000L
        private const val INTERVALO_ENTRE_SUBIDAS_MS = 30_000L

        @Volatile
        private var ultimaSubidaEm = 0L

        /** O serviço está de pé neste processo, recebendo leituras. */
        @Volatile
        var dePe = false
            private set

        /**
         * Sobe o serviço. Falso se o Android recusou: em segundo plano só é aceito a
         * partir de aviso da cerca, de transição de atividade ou de leitura de
         * localização, ou com o app sem restrição de bateria.
         */
        fun subir(context: Context): Boolean {
            if (dePe) return true
            ultimaSubidaEm = SystemClock.elapsedRealtime()
            return try {
                ContextCompat.startForegroundService(context, Intent(context, ServicoDePercurso::class.java))
                true
            } catch (_: IllegalStateException) {
                false
            } catch (_: SecurityException) {
                false
            }
        }

        /**
         * O serviço foi recusado antes e a coleta segue pelo receptor de eventos. Cada
         * evento que chega depois é uma nova chance: aviso de cerca, de atividade e
         * leitura de localização são contextos em que o Android aceita a subida.
         */
        fun retomar(context: Context) {
            if (dePe || SystemClock.elapsedRealtime() - ultimaSubidaEm < INTERVALO_ENTRE_SUBIDAS_MS) return
            val armazem = Armazem(context)
            if (!armazem.ativo || armazem.situacao.coleta != Coleta.ALTA_PRECISAO) return
            if (!Permissoes.segundoPlano(context)) return
            subir(context)
        }

        fun parar(context: Context) {
            context.stopService(Intent(context, ServicoDePercurso::class.java))
        }
    }
}
