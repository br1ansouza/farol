package dev.br1ansouza.farol.localizacao

import android.annotation.SuppressLint
import android.content.Context
import android.location.Location
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.PeriodicWorkRequest
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import com.google.android.gms.location.CurrentLocationRequest
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.Priority
import com.google.android.gms.tasks.Tasks
import java.util.concurrent.CountDownLatch
import java.util.concurrent.ExecutionException
import java.util.concurrent.TimeUnit
import java.util.concurrent.TimeoutException

/**
 * Conferência periódica da coleta, a cada quinze minutos, com o app fechado.
 *
 * O Android derruba a cerca quando a localização é desligada e religada, deixa
 * de avisar transição de atividade depois de atualizar os serviços do Google e
 * pode encerrar o serviço de percurso. Nada disso chega ao app como erro: a
 * coleta só para. Aqui tudo é armado de novo a partir do que está salvo, o que
 * venceu pelo relógio é encerrado, e uma leitura mostra onde o aparelho está:
 * é o batimento de quem está parado e o que percebe a saída que a cerca perdeu.
 *
 * Custo por rodada: uma leitura por Wi-Fi e antenas e, só onde a rede não
 * localiza, alguns segundos de GPS. Em percurso não lê nada: o serviço já lê.
 */
class Vigia(context: Context, parametros: WorkerParameters) : Worker(context, parametros) {

    override fun doWork(): Result {
        val app = applicationContext
        val armazem = Armazem(app)
        if (!armazem.ativo || !armazem.membro) return Result.success()
        armazem.contar(Contador.CONFERENCIAS)

        aguardar { aoTerminar -> Motor.conferir(app, aoTerminar) }

        if (armazem.situacao.coleta != Coleta.ALTA_PRECISAO) {
            leitura(app)?.let { local ->
                aguardar { aoTerminar ->
                    Motor.receber(app, listOf(Evento.NovaPosicao(Motor.amostraDe(local))), aoTerminar)
                }
            }
        }

        // Não furar o horário do batimento a cada conferência de quinze minutos.
        val primeira = Fila.de(app).proximas(1).firstOrNull()
        if (primeira != null && !Batimento.podeEsperar(armazem.situacao.estado, primeira, System.currentTimeMillis())) {
            Remessa.pedir(app)
        }
        return Result.success()
    }

    /** Espera a fila de eventos processar o pedido, para a rodada seguir com a situação já atualizada. */
    private fun aguardar(pedir: (() -> Unit) -> Unit) {
        val pronto = CountDownLatch(1)
        pedir { pronto.countDown() }
        pronto.await(ESPERA_DA_FILA_S, TimeUnit.SECONDS)
    }

    /**
     * Uma leitura por Wi-Fi e antenas, que gasta pouco. Se ela não vier ou vier
     * imprecisa demais para valer, uma de GPS, por poucos segundos.
     */
    @SuppressLint("MissingPermission")
    private fun leitura(app: Context): Location? {
        if (!Permissoes.segundoPlano(app)) return null
        val economica = ler(app, Priority.PRIORITY_BALANCED_POWER_ACCURACY)
        if (economica != null && economica.hasAccuracy() && economica.accuracy <= Parametros().precisaoMaximaM) {
            return economica
        }
        return ler(app, Priority.PRIORITY_HIGH_ACCURACY) ?: economica
    }

    @SuppressLint("MissingPermission")
    private fun ler(app: Context, prioridade: Int): Location? {
        val pedido = CurrentLocationRequest.Builder()
            .setPriority(prioridade)
            .setMaxUpdateAgeMillis(TimeUnit.MINUTES.toMillis(1))
            .setDurationMillis(TimeUnit.SECONDS.toMillis(DURACAO_DA_LEITURA_S))
            .build()
        val tarefa = LocationServices.getFusedLocationProviderClient(app).getCurrentLocation(pedido, null)
        return try {
            Tasks.await(tarefa, DURACAO_DA_LEITURA_S + 5, TimeUnit.SECONDS)
        } catch (_: ExecutionException) {
            null
        } catch (_: TimeoutException) {
            null
        } catch (_: InterruptedException) {
            Thread.currentThread().interrupt()
            null
        }
    }

    companion object {
        private const val TRABALHO = "conferencia_da_coleta"
        private const val INTERVALO_MIN = 15L
        private const val DURACAO_DA_LEITURA_S = 20L
        private const val ESPERA_DA_FILA_S = 30L

        /** Chamar de novo não duplica nem atrasa a próxima rodada. */
        fun agendar(context: Context) {
            val pedido = PeriodicWorkRequest.Builder(Vigia::class.java, INTERVALO_MIN, TimeUnit.MINUTES).build()
            WorkManager.getInstance(context)
                .enqueueUniquePeriodicWork(TRABALHO, ExistingPeriodicWorkPolicy.KEEP, pedido)
        }

        fun cancelar(context: Context) {
            WorkManager.getInstance(context).cancelUniqueWork(TRABALHO)
        }
    }
}
