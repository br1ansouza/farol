package dev.br1ansouza.farol.localizacao

import kotlin.math.asin
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * Decide, sem tocar em nada do Android, em que estado o aparelho está e o que
 * precisa ficar ligado. Regra central: GPS de alta precisão só durante percurso
 * e nos poucos minutos em que se descobre se uma saída é percurso.
 */

enum class Estado(val nome: String) {
    PARADO("parado"),
    ANDANDO("andando"),
    EM_VEICULO("em_veiculo"),
}

enum class Atividade { PARADO, A_PE, EM_VEICULO }

/** O que o Android deve manter ligado. Cada nível gasta mais que o anterior. */
enum class Coleta {
    /** Só a cerca, o reconhecimento de atividade e a conferência periódica; nada de GPS contínuo. */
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
    /** Pior que isto a leitura não serve nem para dizer que o aparelho saiu do lugar. */
    val precisaoMaximaParaSairM: Float = 2_000f,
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
    /** Quanto tempo o GPS fica ligado, ao sair de onde estava, para ver se é veículo. */
    val janelaDeSondagemMs: Long = 3 * 60_000L,
    /** ~9 km/h: mais rápido que caminhada. Pode ser veículo em trânsito lento, e a sondagem continua. */
    val velocidadeAcimaDeCaminhadaMs: Float = 2.5f,
    /** Em movimento e sem leitura aceita por este tempo: o aparelho parou onde foi visto por último. */
    val silencioMaximoMs: Long = 10 * 60_000L,
    /** Intervalo mínimo entre duas leituras avulsas de GPS, pedidas quando a rede não localiza. */
    val intervaloDaLeituraAvulsaMs: Long = 2 * 60_000L,
    /** Leitura mais velha que a última por menos que isto é repetida ou fora de ordem. */
    val atrasoMaximoDeLeituraMs: Long = 5 * 60_000L,
    val bateriaEconomia: Int = 10,
    /** Sai da economia só com folga, para não ficar alternando no limite. */
    val bateriaNormal: Int = 15,
)

sealed interface Evento {
    data class MudouAtividade(val atividade: Atividade, val emMs: Long) : Evento
    data class SaiuDaCerca(val emMs: Long) : Evento
    data class NovaPosicao(val amostra: Amostra) : Evento
    data class Bateria(val nivel: Int) : Evento

    /** O tempo passou sem leitura nova: encerra o que depende de prazo. */
    data class Relogio(val emMs: Long) : Evento
}

sealed interface Efeito {
    data class Coletar(val coleta: Coleta) : Efeito
    data class ArmarCerca(val cerca: Cerca) : Efeito
    data object DesarmarCerca : Efeito
    data class Gravar(val amostra: Amostra, val estado: Estado) : Efeito

    /** Mudança de estado: não esperar o próximo lote para o grupo ficar sabendo. */
    data object EnviarAgora : Efeito

    /** Uma leitura avulsa de GPS: a rede não está conseguindo dizer onde o aparelho está. */
    data object LerComGps : Efeito
}

data class Situacao(
    val estado: Estado = Estado.PARADO,
    val cerca: Cerca? = null,
    val economia: Boolean = false,
    val ultima: Amostra? = null,
    /** Onde e desde quando o aparelho está no mesmo lugar, enquanto se decide se parou. */
    val ancoraParada: Amostra? = null,
    val rapidasSeguidas: Int = 0,
    /** Desde quando o aparelho está neste estado. */
    val desde: Long? = null,
    /** Andando com o GPS ligado para descobrir se a saída é de veículo: desde quando. */
    val sondagemDesde: Long? = null,
    /** Quando foi pedida a última leitura avulsa de GPS. */
    val leituraAvulsaEm: Long? = null,
) {
    val coleta: Coleta
        get() = when {
            estado == Estado.PARADO || economia -> Coleta.BATIMENTO
            estado == Estado.EM_VEICULO || sondagemDesde != null -> Coleta.ALTA_PRECISAO
            else -> Coleta.BALANCEADA
        }
}

data class Resultado(val situacao: Situacao, val efeitos: List<Efeito>)

class MaquinaDeEstados(private val p: Parametros = Parametros()) {

    fun aplicar(atual: Situacao, evento: Evento): Resultado {
        val proxima = when (evento) {
            is Evento.MudouAtividade -> comAtividade(atual, evento)
            is Evento.SaiuDaCerca -> if (atual.estado == Estado.PARADO) sair(atual, evento.emMs) else atual
            is Evento.NovaPosicao -> comPosicao(atual, evento.amostra)
            is Evento.Bateria -> comBateria(atual, evento.nivel)
            is Evento.Relogio -> comRelogio(atual, evento.emMs)
        }
        return Resultado(proxima, efeitos(atual, proxima, evento))
    }

    private fun comAtividade(atual: Situacao, evento: Evento.MudouAtividade): Situacao =
        when (evento.atividade) {
            Atividade.EM_VEICULO -> mudar(atual, Estado.EM_VEICULO, evento.emMs)
            // Andar dentro de casa não liga coleta nenhuma: parado só sai pela cerca ou por veículo.
            Atividade.A_PE ->
                if (atual.estado == Estado.PARADO) atual else mudar(atual, Estado.ANDANDO, evento.emMs)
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
        if (repetida(atual.ultima, amostra)) return atual
        if (amostra.precisaoM > p.precisaoMaximaM) return comLeituraImprecisa(atual, amostra)
        val base = atual.copy(ultima = amostra)

        return when (atual.estado) {
            Estado.PARADO -> {
                val cerca = atual.cerca
                when {
                    cerca == null -> base.copy(cerca = cercaEm(amostra))
                    foraDaCerca(cerca, amostra) -> sair(base, amostra.emMs)
                    else -> base
                }
            }

            Estado.ANDANDO -> {
                val rapidas = if (rapida(amostra)) atual.rapidasSeguidas + 1 else 0
                if (rapidas >= p.amostrasParaVeiculo || deslocouRapido(atual.ultima, amostra)) {
                    mudar(base, Estado.EM_VEICULO, amostra.emMs)
                } else {
                    talvezParar(
                        base.copy(rapidasSeguidas = rapidas, sondagemDesde = sondagemDepoisDe(atual, amostra)),
                        amostra,
                        p.tempoParaPararAndandoMs,
                    )
                }
            }

            Estado.EM_VEICULO -> talvezParar(base, amostra, p.tempoParaPararVeiculoMs)
        }
    }

    /**
     * Leitura imprecisa demais para gravar ainda diz alguma coisa: parado, que o
     * aparelho já está longe da cerca; andando, que a rede não localiza aqui e
     * vale uma leitura de GPS de vez em quando.
     */
    private fun comLeituraImprecisa(atual: Situacao, amostra: Amostra): Situacao = when (atual.estado) {
        Estado.PARADO -> {
            val cerca = atual.cerca
            if (cerca != null && foraDaCerca(cerca, amostra)) sair(atual, amostra.emMs) else atual
        }

        Estado.ANDANDO -> {
            val ultimoPedido = atual.leituraAvulsaEm
            val naHora = ultimoPedido == null || amostra.emMs - ultimoPedido >= p.intervaloDaLeituraAvulsaMs
            if (atual.coleta == Coleta.BALANCEADA && naHora) atual.copy(leituraAvulsaEm = amostra.emMs) else atual
        }

        Estado.EM_VEICULO -> atual
    }

    private fun comRelogio(atual: Situacao, emMs: Long): Situacao {
        if (atual.estado == Estado.PARADO) return atual

        val ultima = atual.ultima
        val ultimaNoticia = max(ultima?.emMs ?: 0L, atual.desde ?: 0L)
        return when {
            // Garagem, túnel, GPS sem sinal: em movimento e sem leitura há muito tempo, o
            // aparelho é dado como parado onde foi visto por último, em vez de ficar
            // com o GPS procurando sinal para sempre.
            ultimaNoticia > 0 && emMs - ultimaNoticia >= p.silencioMaximoMs ->
                mudar(atual, Estado.PARADO, emMs).copy(cerca = ultima?.let(::cercaEm))

            sondagemVencida(atual, emMs) -> atual.copy(sondagemDesde = null)
            else -> atual
        }
    }

    private fun talvezParar(atual: Situacao, amostra: Amostra, tempoMs: Long): Situacao {
        val ancora = atual.ancoraParada
        // Leitura de rede oscila mais que o raio de parada: a margem de erro das duas entra na conta.
        val noMesmoLugar = ancora != null &&
            distanciaM(ancora.lat, ancora.lon, amostra.lat, amostra.lon) <=
            max(p.raioParadaM, ancora.precisaoM + amostra.precisaoM) &&
            (amostra.velocidadeMs ?: 0f) <= p.velocidadeParadoMs

        return when {
            ancora == null || !noMesmoLugar -> atual.copy(ancoraParada = amostra)
            amostra.emMs - ancora.emMs >= tempoMs ->
                mudar(atual, Estado.PARADO, amostra.emMs).copy(cerca = cercaEm(amostra))
            else -> atual
        }
    }

    private fun mudar(atual: Situacao, novo: Estado, emMs: Long): Situacao =
        if (atual.estado == novo) {
            atual
        } else {
            atual.copy(
                estado = novo,
                cerca = if (novo == Estado.PARADO) atual.cerca else null,
                ancoraParada = null,
                rapidasSeguidas = 0,
                desde = emMs,
                sondagemDesde = null,
                leituraAvulsaEm = null,
            )
        }

    /**
     * Saiu de onde estava parado. A cerca avisa com minutos de atraso e a leitura
     * de rede vem espaçada: se for veículo, o começo do percurso se perderia. Por
     * isso o GPS liga já, por uma janela curta, até mostrar veículo ou caminhada.
     */
    private fun sair(atual: Situacao, emMs: Long): Situacao =
        mudar(atual, Estado.ANDANDO, emMs).copy(sondagemDesde = emMs)

    private fun sondagemDepoisDe(atual: Situacao, amostra: Amostra): Long? = when {
        atual.sondagemDesde == null -> null
        (amostra.velocidadeMs ?: 0f) >= p.velocidadeAcimaDeCaminhadaMs -> amostra.emMs
        sondagemVencida(atual, amostra.emMs) -> null
        else -> atual.sondagemDesde
    }

    private fun sondagemVencida(atual: Situacao, emMs: Long): Boolean =
        atual.sondagemDesde != null && emMs - atual.sondagemDesde >= p.janelaDeSondagemMs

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

    /** A mesma leitura entregue por dois caminhos, ou uma que chegou depois de outra mais nova. */
    private fun repetida(ultima: Amostra?, amostra: Amostra): Boolean =
        ultima != null && amostra.emMs <= ultima.emMs && ultima.emMs - amostra.emMs < p.atrasoMaximoDeLeituraMs

    /**
     * A margem de erro da leitura entra na conta. Leitura imprecisa (de antena)
     * erra além da margem que informa com frequência: para ela a folga é dobrada,
     * e pior que o limite nem é considerada.
     */
    private fun foraDaCerca(cerca: Cerca, amostra: Amostra): Boolean {
        if (amostra.precisaoM > p.precisaoMaximaParaSairM) return false
        val folga = if (amostra.precisaoM > p.precisaoMaximaM) 2 * amostra.precisaoM else amostra.precisaoM
        return distanciaM(cerca.lat, cerca.lon, amostra.lat, amostra.lon) > cerca.raioM + folga
    }

    private fun cercaEm(amostra: Amostra) = Cerca(amostra.lat, amostra.lon, p.raioCercaM)

    private fun efeitos(antes: Situacao, depois: Situacao, evento: Evento): List<Efeito> = buildList {
        val amostra = (evento as? Evento.NovaPosicao)?.amostra
        // Gravada é a leitura que a máquina aceitou: precisa o bastante e mais nova que a anterior.
        if (amostra != null && depois.ultima == amostra && antes.ultima != amostra) {
            add(Efeito.Gravar(amostra, depois.estado))
        }
        if (depois.cerca != antes.cerca) {
            add(depois.cerca?.let { Efeito.ArmarCerca(it) } ?: Efeito.DesarmarCerca)
        }
        if (depois.coleta != antes.coleta) add(Efeito.Coletar(depois.coleta))
        if (depois.leituraAvulsaEm != null && depois.leituraAvulsaEm != antes.leituraAvulsaEm) add(Efeito.LerComGps)
        if (depois.estado != antes.estado || (antes.ultima == null && depois.ultima != null)) {
            add(Efeito.EnviarAgora)
        }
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
