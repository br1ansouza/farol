package dev.br1ansouza.farol.localizacao

import android.content.Context
import android.location.Location
import java.util.concurrent.Executors

/**
 * Ponto único por onde todo evento passa. Uma fila só, para dois eventos nunca
 * lerem e gravarem a situação ao mesmo tempo.
 */
object Motor {
    private val executor = Executors.newSingleThreadExecutor()
    private val maquina = MaquinaDeEstados()

    fun receber(context: Context, eventos: List<Evento>, aoTerminar: () -> Unit = {}) {
        val app = context.applicationContext
        executor.execute {
            try {
                eventos.forEach { processar(app, it) }
                ServicoDePercurso.retomar(app)
            } finally {
                aoTerminar()
            }
        }
    }

    fun ativar(context: Context) {
        val app = context.applicationContext
        executor.execute {
            val armazem = Armazem(app)
            armazem.ativo = true
            armazem.situacao = Situacao()
            Atuadores.rearmar(app, armazem.situacao)
        }
    }

    fun desativar(context: Context) {
        val app = context.applicationContext
        executor.execute {
            Armazem(app).ativo = false
            Atuadores.desligarTudo(app)
        }
    }

    fun rearmar(context: Context, aoTerminar: () -> Unit = {}) {
        val app = context.applicationContext
        executor.execute {
            try {
                val armazem = Armazem(app)
                if (armazem.ativo) Atuadores.rearmar(app, armazem.situacao)
            } finally {
                aoTerminar()
            }
        }
    }

    /**
     * Conferência periódica: religa o que o Android possa ter derrubado e deixa a
     * máquina de estados encerrar o que venceu pelo relógio.
     */
    fun conferir(context: Context, aoTerminar: () -> Unit = {}) {
        val app = context.applicationContext
        executor.execute {
            try {
                val armazem = Armazem(app)
                if (armazem.ativo) {
                    Atuadores.rearmar(app, armazem.situacao)
                    processar(app, Evento.Relogio(System.currentTimeMillis()))
                }
            } finally {
                aoTerminar()
            }
        }
    }

    fun amostraDe(location: Location) = Amostra(
        lat = location.latitude,
        lon = location.longitude,
        precisaoM = if (location.hasAccuracy()) location.accuracy else Float.MAX_VALUE,
        velocidadeMs = if (location.hasSpeed()) location.speed else null,
        rumoGraus = if (location.hasBearing()) location.bearing else null,
        emMs = location.time,
    )

    private fun processar(app: Context, evento: Evento) {
        val armazem = Armazem(app)
        if (!armazem.ativo) return

        // A bateria entra junto de cada posição: é quando a decisão de coleta importa.
        val eventos = if (evento is Evento.NovaPosicao) {
            listOfNotNull(Atuadores.bateria(app)?.let { Evento.Bateria(it) }, evento)
        } else {
            listOf(evento)
        }

        for (cada in eventos) {
            val resultado = maquina.aplicar(armazem.situacao, cada)
            armazem.situacao = resultado.situacao
            resultado.efeitos.forEach { Atuadores.aplicar(app, it, resultado.situacao) }
        }
    }
}
