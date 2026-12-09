package dev.br1ansouza.farol.localizacao

import kotlin.math.asin
import kotlin.math.cos
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * Decide, sem tocar em nada do Android, em que estado o aparelho está e o que
 * precisa ficar ligado. Regra central: GPS de alta precisão só durante percurso.
 */

enum class Estado(val nome: String) {
    PARADO("parado"),
    ANDANDO("andando"),
    EM_VEICULO("em_veiculo"),
}

enum class Atividade { PARADO, A_PE, EM_VEICULO }

/** O que o Android deve manter ligado. Cada nível gasta mais que o anterior. */
enum class Coleta {
    /** Só a cerca e o reconhecimento de atividade; uma posição de baixo consumo de tempos em tempos. */
    BATIMENTO,

    /** Precisão balanceada, intervalo de minutos, sem serviço em primeiro plano. */
    BALANCEADA,

    /** Serviço em primeiro plano com GPS a cada poucos segundos. */
    ALTA_PRECISAO,
}

data class Amostra(
    val lat: Double,
    val lon: Double,
    val precisaoM: Float,
    val velocidadeMs: Float?,
    val rumoGraus: Float?,
    val emMs: Long,
)

data class Cerca(val lat: Double, val lon: Double, val raioM: Float)

data class Parametros(
    val raioCercaM: Float = 150f,
    /** Abaixo disso o geofence do Android responde mal. */
    val precisaoMaximaM: Float = 100f,
    /** ~25 km/h: acima disso não é caminhada. */
    val velocidadeVeiculoMs: Float = 7f,
    val amostrasParaVeiculo: Int = 2,
    /** Intervalo mínimo entre duas leituras para a velocidade média entre elas valer. */
    val intervaloMinimoDaMediaMs: Long = 30_000L,
    /** Abaixo disso conta como parado no lugar. */
    val velocidadeParadoMs: Float = 1f,
    val raioParadaM: Float = 60f,
    val tempoParaPararAndandoMs: Long = 3 * 60_000L,
    val tempoParaPararVeiculoMs: Long = 4 * 60_000L,
    val bateriaEconomia: Int = 10,
    /** Sai da economia só com folga, para não ficar alternando no limite. */
    val bateriaNormal: Int = 15,
)

sealed interface Evento {
    data class MudouAtividade(val atividade: Atividade, val emMs: Long) : Evento
    data class SaiuDaCerca(val emMs: Long) : Evento
    data class NovaPosicao(val amostra: Amostra) : Evento
    data class Bateria(val nivel: Int) : Evento
}

sealed interface Efeito {
    data class Coletar(val coleta: Coleta) : Efeito
    data class ArmarCerca(val cerca: Cerca) : Efeito
    data object DesarmarCerca : Efeito
    data class Gravar(val amostra: Amostra, val estado: Estado) : Efeito

    /** Mudança de estado: não esperar o próximo lote para o grupo ficar sabendo. */
    data object EnviarAgora : Efeito
}

data class Situacao(
    val estado: Estado = Estado.PARADO,
    val cerca: Cerca? = null,
    val economia: Boolean = false,
    val ultima: Amostra? = null,
    /** Onde e desde quando o aparelho está no mesmo lugar, enquanto se decide se parou. */
    val ancoraParada: Amostra? = null,
    val rapidasSeguidas: Int = 0,
) {
    val coleta: Coleta
        get() = when {
            estado == Estado.PARADO || economia -> Coleta.BATIMENTO
            estado == Estado.ANDANDO -> Coleta.BALANCEADA
            else -> Coleta.ALTA_PRECISAO
        }
}

data class Resultado(val situacao: Situacao, val efeitos: List<Efeito>)

class MaquinaDeEstados(private val p: Parametros = Parametros()) {

    fun aplicar(atual: Situacao, evento: Evento): Resultado {
        val proxima = when (evento) {
            is Evento.MudouAtividade -> comAtividade(atual, evento)
            is Evento.SaiuDaCerca -> if (atual.estado == Estado.PARADO) mudar(atual, Estado.ANDANDO) else atual
            is Evento.NovaPosicao -> comPosicao(atual, evento.amostra)
            is Evento.Bateria -> comBateria(atual, evento.nivel)
        }
        return Resultado(proxima, efeitos(atual, proxima, evento))
    }

    private fun comAtividade(atual: Situacao, evento: Evento.MudouAtividade): Situacao =
        when (evento.atividade) {
            Atividade.EM_VEICULO -> mudar(atual, Estado.EM_VEICULO)
            // Andar dentro de casa não liga coleta nenhuma: parado só sai pela cerca ou por veículo.
            Atividade.A_PE -> if (atual.estado == Estado.PARADO) atual else mudar(atual, Estado.ANDANDO)
            // "Parado" do sensor sozinho não encerra nada: semáforo e fila também são parado.
            // Quem encerra é ficar no mesmo lugar pelo tempo configurado.
            Atividade.PARADO -> atual
        }

    private fun comBateria(atual: Situacao, nivel: Int): Situacao = when {
        nivel <= p.bateriaEconomia -> atual.copy(economia = true)
        nivel >= p.bateriaNormal -> atual.copy(economia = false)
        else -> atual
    }

    private fun comPosicao(atual: Situacao, amostra: Amostra): Situacao {
        if (amostra.precisaoM > p.precisaoMaximaM) return atual
        val base = atual.copy(ultima = amostra)

        return when (atual.estado) {
            Estado.PARADO -> {
                val cerca = atual.cerca
                when {
                    cerca == null -> base.copy(cerca = cercaEm(amostra))
                    distanciaM(cerca.lat, cerca.lon, amostra.lat, amostra.lon) > cerca.raioM + amostra.precisaoM ->
                        mudar(base, Estado.ANDANDO)
                    else -> base
                }
            }

            Estado.ANDANDO -> {
                val rapidas = if (rapida(amostra)) atual.rapidasSeguidas + 1 else 0
                if (rapidas >= p.amostrasParaVeiculo || deslocouRapido(atual.ultima, amostra)) {
                    mudar(base, Estado.EM_VEICULO)
                } else {
                    talvezParar(base.copy(rapidasSeguidas = rapidas), amostra, p.tempoParaPararAndandoMs)
                }
            }

            Estado.EM_VEICULO -> talvezParar(base, amostra, p.tempoParaPararVeiculoMs)
        }
    }

    private fun talvezParar(atual: Situacao, amostra: Amostra, tempoMs: Long): Situacao {
        val ancora = atual.ancoraParada
        val noMesmoLugar = ancora != null &&
            distanciaM(ancora.lat, ancora.lon, amostra.lat, amostra.lon) <= p.raioParadaM &&
            (amostra.velocidadeMs ?: 0f) <= p.velocidadeParadoMs

        return when {
            ancora == null || !noMesmoLugar -> atual.copy(ancoraParada = amostra)
            amostra.emMs - ancora.emMs >= tempoMs -> mudar(atual, Estado.PARADO).copy(cerca = cercaEm(amostra))
            else -> atual
        }
    }

    private fun mudar(atual: Situacao, novo: Estado): Situacao =
        if (atual.estado == novo) {
            atual
        } else {
            atual.copy(
                estado = novo,
                cerca = if (novo == Estado.PARADO) atual.cerca else null,
                ancoraParada = null,
                rapidasSeguidas = 0,
            )
        }

    private fun rapida(amostra: Amostra): Boolean =
        (amostra.velocidadeMs ?: 0f) >= p.velocidadeVeiculoMs

    /**
     * Fora do percurso a leitura vem da rede (Wi-Fi e antenas), que não informa
     * velocidade. O que mostra que o aparelho está em um veículo é o quanto ele
     * se deslocou desde a leitura anterior. Por ser a média de pelo menos meio
     * minuto, uma leitura basta, diferente do pico instantâneo do GPS.
     */
    private fun deslocouRapido(anterior: Amostra?, amostra: Amostra): Boolean {
        if (anterior == null) return false
        val intervaloMs = amostra.emMs - anterior.emMs
        if (intervaloMs < p.intervaloMinimoDaMediaMs) return false
        val metros = distanciaM(anterior.lat, anterior.lon, amostra.lat, amostra.lon)
        // Deslocamento dentro da margem de erro das duas leituras pode ser só ruído.
        if (metros <= anterior.precisaoM + amostra.precisaoM) return false
        return metros / (intervaloMs / 1000.0) >= p.velocidadeVeiculoMs
    }

    private fun cercaEm(amostra: Amostra) = Cerca(amostra.lat, amostra.lon, p.raioCercaM)

    private fun efeitos(antes: Situacao, depois: Situacao, evento: Evento): List<Efeito> = buildList {
        if (evento is Evento.NovaPosicao && evento.amostra.precisaoM <= p.precisaoMaximaM) {
            add(Efeito.Gravar(evento.amostra, depois.estado))
        }
        if (depois.cerca != antes.cerca) {
            add(depois.cerca?.let { Efeito.ArmarCerca(it) } ?: Efeito.DesarmarCerca)
        }
        if (depois.coleta != antes.coleta) add(Efeito.Coletar(depois.coleta))
        if (depois.estado != antes.estado) add(Efeito.EnviarAgora)
    }

    companion object {
        private const val RAIO_DA_TERRA_M = 6_371_000.0

        fun distanciaM(lat1: Double, lon1: Double, lat2: Double, lon2: Double): Double {
            val dLat = Math.toRadians(lat2 - lat1)
            val dLon = Math.toRadians(lon2 - lon1)
            val a = sin(dLat / 2).pow(2) +
                cos(Math.toRadians(lat1)) * cos(Math.toRadians(lat2)) * sin(dLon / 2).pow(2)
            return 2 * RAIO_DA_TERRA_M * asin(sqrt(a))
        }
    }
}
