package dev.br1ansouza.farol.recados

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.ConnectivityManager
import android.net.Network
import android.os.IBinder
import android.os.PowerManager
import android.os.SystemClock
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import dev.br1ansouza.farol.MainActivity
import dev.br1ansouza.farol.R
import dev.br1ansouza.farol.acesso.Api
import dev.br1ansouza.farol.acesso.Sessao
import dev.br1ansouza.farol.localizacao.Armazem
import dev.br1ansouza.farol.localizacao.Contador
import dev.br1ansouza.farol.widget.Widgets
import java.io.IOException
import java.net.HttpURLConnection
import kotlin.concurrent.thread

/**
 * Mantém uma conexão aberta com o servidor para o recado chegar em segundos,
 * com a tela bloqueada, em outro app ou em qualquer tela do Farol.
 *
 * O servidor só avisa que há recado; o texto é buscado em seguida, em requisição
 * assinada. De tempos em tempos chega um pulso, que mantém a conexão viva e
 * acorda o aparelho por um instante: é o preço, em bateria, de não depender de
 * um serviço de push de terceiros. Com o Android em repouso profundo a rede só
 * continua disponível se o Farol estiver sem restrição de bateria.
 */
class ServicoDeRecados : Service() {
    private enum class Fim { NORMAL, FALHA, REMOVIDO }

    @Volatile
    private var ativo = false

    @Volatile
    private var conexao: HttpURLConnection? = null

    @Volatile
    private var fio: Thread? = null
    private var deRede: ConnectivityManager.NetworkCallback? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // Antes de qualquer outra coisa: quem sobe um serviço em primeiro plano e não
        // o promove em poucos segundos é derrubado pelo Android.
        try {
            ServiceCompat.startForeground(
                this,
                ID_DA_NOTIFICACAO,
                notificacao(),
                ServiceInfo.FOREGROUND_SERVICE_TYPE_REMOTE_MESSAGING,
            )
        } catch (_: RuntimeException) {
            stopSelf()
            return START_NOT_STICKY
        }

        if (!Armazem(this).membro) {
            stopSelf()
            return START_NOT_STICKY
        }

        if (fio?.isAlive != true) {
            ativo = true
            escutando = true
            fio = thread(name = "farol-recados") {
                try {
                    escutar()
                } finally {
                    escutando = false
                    conectado = false
                }
            }
            observarRede()
        }
        // Se o sistema encerrar o serviço, ele volta sozinho.
        return START_STICKY
    }

    override fun onDestroy() {
        ativo = false
        escutando = false
        deRede?.let { retorno ->
            try {
                getSystemService(ConnectivityManager::class.java).unregisterNetworkCallback(retorno)
            } catch (_: RuntimeException) {
                // Já não estava registrado.
            }
        }
        deRede = null
        soltar()
        fio?.interrupt()
        super.onDestroy()
    }

    private fun escutar() {
        var falhas = 0
        while (ativo) {
            val fim = try {
                ouvir()
            } catch (_: IOException) {
                Fim.FALHA
            } catch (_: RuntimeException) {
                Fim.FALHA
            }
            if (!ativo) return

            when (fim) {
                // O servidor não reconhece mais este aparelho: foi removido do grupo.
                Fim.REMOVIDO -> {
                    Sessao.encerrar(applicationContext)
                    Widgets.redesenhar(applicationContext)
                    return
                }
                Fim.NORMAL -> falhas = 0
                Fim.FALHA -> falhas++
            }
            if (falhas > 0) esperar(falhas)
        }
    }

    /** Uma conexão, do começo ao fim. O servidor a encerra de tempos em tempos e outra é aberta. */
    private fun ouvir(): Fim {
        val aberta = Api.fluxoAssinado(applicationContext, CAMINHO, ESPERA_DE_LEITURA_MS) ?: return Fim.FALHA
        val inicio = SystemClock.elapsedRealtime()
        conexao = aberta
        try {
            when (aberta.responseCode) {
                HttpURLConnection.HTTP_OK -> conectado = true
                HttpURLConnection.HTTP_UNAUTHORIZED -> return Fim.REMOVIDO
                else -> return Fim.FALHA
            }
            aberta.inputStream.bufferedReader().use { leitor ->
                while (ativo) {
                    val linha = leitor.readLine() ?: break
                    // Linha "data:" é aviso de recado; o resto é pulso.
                    if (linha.startsWith("data:")) {
                        Armazem(applicationContext).contar(Contador.AVISOS_DE_RECADO)
                        acordado { Recados.conferir(applicationContext) }
                    }
                }
            }
        } finally {
            conexao = null
            conectado = false
            aberta.disconnect()
        }
        // Conexão que termina cedo demais conta como falha, para não martelar o servidor.
        return if (SystemClock.elapsedRealtime() - inicio < DURACAO_MINIMA_MS) Fim.FALHA else Fim.NORMAL
    }

    /** Segura o processador acordado enquanto busca o recado e mostra a notificação. */
    private fun acordado(bloco: () -> Unit) {
        val trava = try {
            getSystemService(PowerManager::class.java)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "farol:recados")
                .apply { acquire(TRAVA_MS) }
        } catch (_: RuntimeException) {
            null
        }
        try {
            bloco()
        } finally {
            try {
                if (trava?.isHeld == true) trava.release()
            } catch (_: RuntimeException) {
                // A trava venceu sozinha.
            }
        }
    }

    /** Recuo entre tentativas: 5 s, 10 s, 20 s... até 5 minutos. A volta da rede interrompe a espera. */
    private fun esperar(falhas: Int) {
        val segundos = minOf(5L shl minOf(falhas - 1, 6), 300L)
        try {
            Thread.sleep(segundos * 1000)
        } catch (_: InterruptedException) {
            // Hora de tentar de novo.
        }
    }

    private fun observarRede() {
        val retorno = object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
                if (conexao == null) fio?.interrupt()
            }

            // Sem isto a leitura ficaria esperando, em uma rede que não existe mais, até o prazo.
            override fun onLost(network: Network) = soltar()
        }
        try {
            getSystemService(ConnectivityManager::class.java).registerDefaultNetworkCallback(retorno)
            deRede = retorno
        } catch (_: RuntimeException) {
            // Sem o aviso de rede, vale o recuo normal.
        }
    }

    /** Fecha a conexão aberta, fora da linha principal: fechar também usa a rede. */
    private fun soltar() {
        val aberta = conexao ?: return
        thread(name = "farol-recados-fecha") {
            try {
                aberta.disconnect()
            } catch (_: RuntimeException) {
                // Já estava fechada.
            }
        }
    }

    private fun notificacao(): Notification {
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(CANAL, getString(R.string.canal_conexao), NotificationManager.IMPORTANCE_LOW).apply {
                setShowBadge(false)
            },
        )
        val abrir = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE,
        )
        return NotificationCompat.Builder(this, CANAL)
            .setSmallIcon(R.drawable.ic_stat_farol)
            .setContentTitle(getString(R.string.notificacao_conexao))
            .setContentText(getString(R.string.notificacao_conexao_detalhe))
            .setOngoing(true)
            .setSilent(true)
            .setOnlyAlertOnce(true)
            // Sem hora: é um estado, não um acontecimento.
            .setShowWhen(false)
            .setPriority(NotificationCompat.PRIORITY_MIN)
            .setVisibility(NotificationCompat.VISIBILITY_SECRET)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setContentIntent(abrir)
            .build()
    }

    companion object {
        private const val CANAL = "conexao"
        private const val ID_DA_NOTIFICACAO = 2
        private const val CAMINHO = "/api/mensagens/fluxo"

        // O servidor manda um pulso a cada 50 s; sem nada por mais que isso, a conexão morreu.
        private const val ESPERA_DE_LEITURA_MS = 120_000
        private const val DURACAO_MINIMA_MS = 30_000L
        private const val TRAVA_MS = 30_000L

        /** A escuta está de pé: o serviço subiu e a linha que lê o servidor está viva. */
        @Volatile
        var escutando = false
            private set

        /** Há uma conexão aberta com o servidor neste instante. */
        @Volatile
        var conectado = false
            private set

        /**
         * Sobe a escuta. Em segundo plano o Android pode recusar; a conferência periódica tenta
         * de novo. Com a escuta já de pé não faz nada: subir de novo publicaria outra vez a
         * notificação fixa, que voltava a aparecer a cada conferência e a cada abertura do app.
         */
        fun ligar(context: Context) {
            if (escutando) return
            try {
                ContextCompat.startForegroundService(context, Intent(context, ServicoDeRecados::class.java))
            } catch (_: RuntimeException) {
                // Recusado agora: fica para a próxima.
            }
        }

        fun desligar(context: Context) {
            context.stopService(Intent(context, ServicoDeRecados::class.java))
        }
    }
}
