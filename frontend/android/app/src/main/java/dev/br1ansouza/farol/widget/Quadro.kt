package dev.br1ansouza.farol.widget

import dev.br1ansouza.farol.resumo.ResumoDaSemana
import java.text.BreakIterator
import java.time.Duration
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import java.util.Locale
import kotlin.math.roundToInt
import kotlin.math.roundToLong

enum class Movimento { PARADO, ANDANDO, EM_VEICULO }

/** O último estado que o servidor conhece de um aparelho. Sem coordenada: o widget não usa. */
data class Leitura(
    val movimento: Movimento,
    val velocidadeMs: Double?,
    val bateria: Int?,
    val vistoEm: Instant,
    val desde: Instant,
    val lugar: String?,
)

data class Pessoa(
    val id: String,
    val nome: String,
    val fotoHash: String?,
    val pausado: Boolean,
    /** É o aparelho em que o widget está. */
    val este: Boolean,
    val leitura: Leitura?,
)

data class Percurso(
    val aparelhoId: String,
    val inicioEm: Instant,
    val origem: String?,
    val destino: String?,
    val duracaoS: Long,
    val distanciaM: Double,
)

/** O grupo como estava na última vez em que o aparelho falou com o servidor. */
data class Retrato(
    val buscadoEm: Instant,
    val pessoas: List<Pessoa>,
    val percursos: List<Percurso>,
)

/** Por que um widget não tem o que mostrar, dito a quem olha. */
enum class Falta(val titulo: String, val detalhe: String) {
    FORA_DE_GRUPO("Sem grupo", "Abra o Farol para criar ou entrar em um grupo."),
    SEM_DADO("Sem dados ainda", "Abra o Farol para carregar o grupo."),
    PESSOA_SAIU("Saiu do grupo", "Toque e segure para escolher outra pessoa."),
}

data class CartaoDaPessoa(
    val titulo: String,
    val detalhe: String,
    val bateria: String?,
    val visto: String?,
)

data class CartaoDePercursos(
    val titulo: String,
    val detalhe: String,
    val ultimo: String?,
    val detalheDoUltimo: String?,
)

data class Distribuicao(val colunas: List<List<Pessoa>>, val ocultas: Int)

/**
 * O que cada widget diz, decidido sem tocar no Android: dá para testar tudo
 * aqui sem aparelho.
 *
 * O widget é redesenhado poucas vezes por dia, para não gastar bateria. Por isso
 * o tempo aparece como hora do relógio ("desde 14:20"), que continua verdade
 * enquanto o widget fica parado na tela; "há 20 min" estaria errado em seguida.
 * Só a partir de dois dias vira "há 3 dias", que muda devagar.
 */
object Quadro {
    // O mesmo prazo do app: sem notícia por mais que isto, a posição já não diz onde a pessoa está.
    private val SEM_SINAL: Duration = Duration.ofHours(3)

    private val BRASIL: Locale = Locale.forLanguageTag("pt-BR")
    private val HORA: DateTimeFormatter = DateTimeFormatter.ofPattern("HH:mm", BRASIL)

    /** Primeira letra ou emoji do nome, para quem não tem foto. */
    fun inicial(nome: String): String {
        val limpo = nome.trim()
        if (limpo.isEmpty()) return "?"
        val fim = BreakIterator.getCharacterInstance(BRASIL).apply { setText(limpo) }.next()
        return limpo.substring(0, fim).uppercase(BRASIL)
    }

    /** "desde 14:20", "desde ontem, 22:10" ou "há 3 dias". */
    fun desde(instante: Instant, agora: Instant, fuso: ZoneId): String =
        when (val dias = diasAtras(instante, agora, fuso)) {
            0L -> "desde ${hora(instante, fuso)}"
            1L -> "desde ontem, ${hora(instante, fuso)}"
            else -> "há $dias dias"
        }

    /** "às 14:20", "ontem, 22:10" ou "há 3 dias". */
    fun quando(instante: Instant, agora: Instant, fuso: ZoneId): String =
        when (val dias = diasAtras(instante, agora, fuso)) {
            0L -> "às ${hora(instante, fuso)}"
            1L -> "ontem, ${hora(instante, fuso)}"
            else -> "há $dias dias"
        }

    fun semSinal(leitura: Leitura, agora: Instant): Boolean =
        Duration.between(leitura.vistoEm, agora) > SEM_SINAL

    /** O widget de uma pessoa: o que ela está fazendo, desde quando, bateria e a hora da última notícia. */
    fun cartaoDaPessoa(pessoa: Pessoa, agora: Instant, fuso: ZoneId): CartaoDaPessoa {
        val leitura = pessoa.leitura
            ?: return CartaoDaPessoa("Sem posição ainda", "Aparece quando compartilhar.", null, null)
        // Quem pausou não está "em casa": a última posição pode já não valer.
        if (pessoa.pausado) {
            return CartaoDaPessoa("Pausado", "Última posição ${quando(leitura.vistoEm, agora, fuso)}", null, null)
        }
        if (semSinal(leitura, agora)) {
            val visto = quando(leitura.vistoEm, agora, fuso)
            val detalhe = if (leitura.lugar != null) "Visto em ${leitura.lugar} $visto" else "Visto $visto"
            return CartaoDaPessoa("Sem sinal", detalhe, null, null)
        }

        val tempo = desde(leitura.desde, agora, fuso)
        val (titulo, detalhe) = when (leitura.movimento) {
            Movimento.EM_VEICULO ->
                "Em movimento" to (leitura.velocidadeMs?.let { "${kmh(it)} km/h · $tempo" } ?: tempo)
            Movimento.ANDANDO -> (leitura.lugar?.let { "Andando em $it" } ?: "Andando") to tempo
            Movimento.PARADO -> (leitura.lugar?.let { "Em $it" } ?: "Parado") to tempo
        }
        return CartaoDaPessoa(
            titulo,
            detalhe,
            leitura.bateria?.let { "$it%" },
            "Visto ${quando(leitura.vistoEm, agora, fuso)}",
        )
    }

    /** A mesma situação em uma linha, para a lista do grupo: "Em Casa desde 14:20". */
    fun linha(pessoa: Pessoa, agora: Instant, fuso: ZoneId): String {
        val leitura = pessoa.leitura ?: return "Sem posição ainda"
        if (pessoa.pausado) return "Pausado"
        // Curto de propósito: em um widget de 2x2 cabem umas vinte letras por linha.
        if (semSinal(leitura, agora)) return "Sem sinal · ${quando(leitura.vistoEm, agora, fuso).removePrefix("às ")}"

        val tempo = desde(leitura.desde, agora, fuso)
        return when (leitura.movimento) {
            Movimento.EM_VEICULO -> "${leitura.velocidadeMs?.let { "${kmh(it)} km/h" } ?: "Em movimento"} $tempo"
            Movimento.ANDANDO -> leitura.lugar?.let { "Andando em $it" } ?: "Andando $tempo"
            Movimento.PARADO -> "${leitura.lugar?.let { "Em $it" } ?: "Parado"} $tempo"
        }
    }

    /**
     * A pessoa de um widget. Sem escolha feita, a primeira que não é este
     * aparelho: quem põe o widget quer acompanhar outra pessoa. Nulo quando a
     * escolhida saiu do grupo.
     */
    fun escolhida(pessoas: List<Pessoa>, id: String?): Pessoa? =
        if (id != null) pessoas.firstOrNull { it.id == id } else emOrdem(pessoas).firstOrNull()

    /** Os outros primeiro; este aparelho por último, porque dele a pessoa já sabe. */
    fun emOrdem(pessoas: List<Pessoa>): List<Pessoa> = pessoas.filterNot { it.este } + pessoas.filter { it.este }

    /**
     * Quem cabe no widget do grupo, pelo tamanho que o launcher deu. Largo, vira
     * duas colunas. Quem não cabe é contado, para o widget dizer que há mais gente.
     */
    fun distribuir(pessoas: List<Pessoa>, larguraDp: Int, alturaDp: Int, escalaDaFonte: Float): Distribuicao {
        val colunas = if (larguraDp >= LARGURA_DE_DUAS_COLUNAS_DP) 2 else 1
        val linha = ESPACO_DA_LINHA_DP + TEXTO_DA_LINHA_DP * escalaDaFonte
        val util = alturaDp - 2 * MARGEM_DP

        val semAviso = maxOf(1, (util / linha).toInt())
        val todas = emOrdem(pessoas)
        val cabem = if (todas.size <= semAviso * colunas) {
            semAviso * colunas
        } else {
            // O aviso "+2 no Farol" ocupa uma linha de texto no pé.
            maxOf(1, ((util - TEXTO_DO_AVISO_DP * escalaDaFonte) / linha).toInt()) * colunas
        }

        val visiveis = todas.take(cabem)
        val porColuna = (visiveis.size + colunas - 1) / colunas
        return Distribuicao(
            if (visiveis.isEmpty()) emptyList() else visiveis.chunked(porColuna),
            todas.size - visiveis.size,
        )
    }

    /** O bloco do último percurso só entra onde sobra altura: cortar texto pela metade é pior que omitir. */
    fun cabeOUltimoPercurso(alturaDp: Int, escalaDaFonte: Float): Boolean =
        alturaDp >= 2 * MARGEM_DP + ROSTO_PEQUENO_DP + TEXTO_DOS_PERCURSOS_DP * escalaDaFonte

    /** A hora da última notícia é a primeira a sair quando a fonte do sistema é grande. */
    fun cabeAHoraDaLeitura(alturaDp: Int, escalaDaFonte: Float): Boolean =
        alturaDp >= 2 * MARGEM_DP + ROSTO_DP + TEXTO_DA_PESSOA_DP * escalaDaFonte

    /** Quanto a pessoa rodou hoje e o último percurso dela, de hoje ou de ontem. */
    fun cartaoDePercursos(percursos: List<Percurso>, aparelhoId: String, agora: Instant, fuso: ZoneId): CartaoDePercursos {
        val dela = percursos.filter { it.aparelhoId == aparelhoId }
        val deHoje = dela.filter { diasAtras(it.inicioEm, agora, fuso) == 0L }
        val ultimo = dela.maxByOrNull { it.inicioEm }

        val quantas = if (deHoje.size == 1) "1 viagem" else "${deHoje.size} viagens"
        return CartaoDePercursos(
            // Sempre um número no lugar do número: dia sem viagem é "0 km", não uma frase em letra grande.
            titulo = if (deHoje.isEmpty()) "0 km" else ResumoDaSemana.distancia(deHoje.sumOf { it.distanciaM }),
            detalhe = if (deHoje.isEmpty()) "sem viagens hoje" else "hoje · $quantas",
            ultimo = ultimo?.let { trajeto(it.origem, it.destino) },
            detalheDoUltimo = ultimo?.let {
                val inicio = if (diasAtras(it.inicioEm, agora, fuso) == 0L) hora(it.inicioEm, fuso) else quando(it.inicioEm, agora, fuso)
                "$inicio · ${duracao(it.duracaoS)} · ${ResumoDaSemana.distancia(it.distanciaM)}"
            },
        )
    }

    /** "Casa → Trabalho" quando os dois lados são lugares do grupo; senão, o que houver. */
    fun trajeto(origem: String?, destino: String?): String = when {
        origem != null && destino != null -> "$origem → $destino"
        origem != null -> "Saiu de $origem"
        destino != null -> "Chegou em $destino"
        else -> "Último percurso"
    }

    /** "23 min", "1 h", "1 h 5 min". */
    fun duracao(segundos: Long): String {
        val minutos = maxOf(1, (segundos / 60.0).roundToLong())
        if (minutos < 60) return "$minutos min"
        val resto = minutos % 60
        return if (resto == 0L) "${minutos / 60} h" else "${minutos / 60} h $resto min"
    }

    /** O começo de ontem, na hora de quem usa o aparelho: de onde se pede os percursos ao servidor. */
    fun inicioDeOntem(agora: Instant, fuso: ZoneId): Instant =
        agora.atZone(fuso).toLocalDate().minusDays(1).atStartOfDay(fuso).toInstant()

    /**
     * Se já passou tempo bastante desde a última busca no servidor. Relógio do
     * aparelho que andou para trás conta como vencido, para o widget não travar.
     */
    fun vencido(buscadoEmMs: Long?, agoraMs: Long, intervaloMs: Long): Boolean =
        buscadoEmMs == null || agoraMs < buscadoEmMs || agoraMs - buscadoEmMs >= intervaloMs

    private fun hora(instante: Instant, fuso: ZoneId): String = HORA.format(instante.atZone(fuso))

    // Dias de calendário, não blocos de 24 h: 23:50 de ontem é "ontem" às 00:10 de hoje.
    private fun diasAtras(instante: Instant, agora: Instant, fuso: ZoneId): Long =
        maxOf(0, ChronoUnit.DAYS.between(instante.atZone(fuso).toLocalDate(), agora.atZone(fuso).toLocalDate()))

    private fun kmh(ms: Double): Int = (ms * 3.6).roundToInt()

    // Medidas dos layouts em res/layout/widget_*.xml, em dp com a fonte do sistema em 100%.
    private const val MARGEM_DP = 12
    private const val ROSTO_DP = 40
    private const val ROSTO_PEQUENO_DP = 24
    private const val ESPACO_DA_LINHA_DP = 8f
    private const val TEXTO_DA_LINHA_DP = 34f
    private const val TEXTO_DO_AVISO_DP = 18f
    private const val TEXTO_DA_PESSOA_DP = 84f
    private const val TEXTO_DOS_PERCURSOS_DP = 104f
    private const val LARGURA_DE_DUAS_COLUNAS_DP = 250
}
