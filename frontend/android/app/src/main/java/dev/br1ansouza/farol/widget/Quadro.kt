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

/** Como o widget de pessoa ou de percursos se arruma, pelo tamanho que o launcher deu. */
enum class Formato {
    /** Dois por dois: foto em cima, texto embaixo. */
    QUADRADO,

    /** Uma linha de altura: foto à esquerda e texto ao lado. */
    FAIXA,

    /** Largo e alto: lado a lado, com letra maior. */
    LARGO,
}

/** A área do widget de pessoa onde a animação mora, quando sobra espaço para ela. */
enum class Pista {
    NENHUMA,

    /** Uma vinheta entre a foto e a bateria: só o assunto da cena. */
    MINI,

    /** Um friso baixo e comprido: o chão e o que está sobre ele. */
    BAIXA,

    /** Com altura: a cena ganha céu, fundo e mais detalhe. */
    ALTA,
}

data class Arranjo(val formato: Formato, val pista: Pista)

/** A cena animada que ocupa a pista do widget de pessoa. */
enum class Cena {
    NENHUMA,

    /** Só a paisagem, sem movimento: parada fora de lugar, pausada ou sem sinal. */
    PARADA,

    /** Parada em um lugar do grupo que é a casa de alguém. */
    CASA,

    /** Parada em qualquer outro lugar do grupo. */
    LUGAR,

    A_PE,
    VEICULO,
}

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
            // A hora vem antes do lugar: onde o texto é cortado, o que some é o lugar.
            val detalhe = if (leitura.lugar != null) "Visto $visto em ${leitura.lugar}" else "Visto $visto"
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

    /**
     * O formato e a pista da cena para um tamanho de widget. Baixo demais para
     * empilhar foto e texto, vira faixa; largo e com altura sobrando, usa letra
     * maior e a cena alta em vez de deixar um vazio. O texto vem primeiro: a pista
     * só existe onde sobra lugar depois dele.
     */
    fun arranjo(larguraDp: Int, alturaDp: Int, escalaDaFonte: Float): Arranjo {
        val largo = cabeOLadoDireito(larguraDp)
        return when {
            alturaDp < 2 * MARGEM_DP + ROSTO_DP + TEXTO_MINIMO_EMPILHADO_DP * escalaDaFonte ->
                Arranjo(Formato.FAIXA, if (largo) Pista.BAIXA else Pista.NENHUMA)
            largo -> Arranjo(Formato.LARGO, Pista.ALTA)
            else -> {
                // No quadrado só cabe uma vinheta, entre a foto e a bateria, e só se houver lugar entre as duas.
                val sobra = larguraDp - 2 * MARGEM_DP - ROSTO_DP - BATERIA_DP * escalaDaFonte
                Arranjo(Formato.QUADRADO, if (sobra >= PISTA_MINIMA_DP) Pista.MINI else Pista.NENHUMA)
            }
        }
    }

    /** Bateria e hora da última notícia só ficam ao lado do texto onde há largura. */
    fun cabeOLadoDireito(larguraDp: Int): Boolean = larguraDp >= LARGURA_DE_DUAS_COLUNAS_DP

    /** Na faixa, o nome é a primeira linha a sair quando a fonte do sistema é grande. */
    fun cabeONomeNaFaixa(alturaDp: Int, escalaDaFonte: Float): Boolean =
        alturaDp >= 2 * MARGEM_DP + TEXTO_MINIMO_EMPILHADO_DP * escalaDaFonte

    /**
     * A altura da cena para ela ocupar toda a largura do lado direito e encostar
     * embaixo, sem sobra nem corte: a cena tem proporção fixa, e o lado direito é
     * uma fração da largura do widget.
     */
    fun alturaDaCenaDp(larguraDp: Int, alturaDp: Int, pista: Pista): Int {
        val (lado, proporcao) = when (pista) {
            Pista.BAIXA -> (larguraDp - FIXO_DA_FAIXA_DP) * LADO_DA_FAIXA to PROPORCAO_DA_CENA_BAIXA
            Pista.ALTA -> (larguraDp - MARGEM_DP) * LADO_DO_LARGO to PROPORCAO_DA_CENA_ALTA
            Pista.MINI, Pista.NENHUMA -> return 0
        }
        return minOf(alturaDp, (lado * proporcao).toInt())
    }

    /**
     * A cena do widget de pessoa. Só se mexe quando o que está escrito é atual:
     * pausado, sem sinal e parado fora de um lugar do grupo ficam com a paisagem
     * parada. Quem ainda não enviou posição não tem cena.
     */
    fun cena(pessoa: Pessoa, agora: Instant): Cena {
        val leitura = pessoa.leitura ?: return Cena.NENHUMA
        if (pessoa.pausado || semSinal(leitura, agora)) return Cena.PARADA
        return when (leitura.movimento) {
            Movimento.EM_VEICULO -> Cena.VEICULO
            Movimento.ANDANDO -> Cena.A_PE
            Movimento.PARADO -> when {
                leitura.lugar == null -> Cena.PARADA
                ehCasa(leitura.lugar) -> Cena.CASA
                else -> Cena.LUGAR
            }
        }
    }

    /**
     * Quem pediu ao Android para remover animações vê a cena parada. O launcher
     * não faz isso sozinho com o desenho do widget; a escala vem das configurações.
     */
    fun cenaSeMexe(cena: Cena, escalaDasAnimacoes: Float): Boolean =
        cena != Cena.NENHUMA && cena != Cena.PARADA && escalaDasAnimacoes > 0f

    // O servidor só manda o nome do lugar: "Casa", "casa da Ana" e "Minha casa" ganham a casinha.
    private fun ehCasa(lugar: String): Boolean =
        lugar.trim().lowercase(BRASIL).split(Regex("\\s+")).any { it == "casa" || it == "lar" }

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

    // Nome, situação em uma linha e "desde": o mínimo que o widget de pessoa mostra.
    private const val TEXTO_MINIMO_EMPILHADO_DP = 58f

    // Os pesos de widget_pessoa_faixa.xml e widget_pessoa_largo.xml, e o que neles tem largura fixa.
    private const val FIXO_DA_FAIXA_DP = 64
    private const val LADO_DA_FAIXA = 0.55f
    private const val LADO_DO_LARGO = 0.54f

    // Altura sobre largura dos desenhos cena_*_baixa.xml e cena_*_alta.xml.
    private const val PROPORCAO_DA_CENA_BAIXA = 58f / 140f
    private const val PROPORCAO_DA_CENA_ALTA = 89f / 106f
    private const val BATERIA_DP = 52f
    private const val PISTA_MINIMA_DP = 40f
    private const val ESPACO_DA_LINHA_DP = 8f
    private const val TEXTO_DA_LINHA_DP = 34f
    private const val TEXTO_DO_AVISO_DP = 18f
    private const val TEXTO_DA_PESSOA_DP = 84f
    private const val TEXTO_DOS_PERCURSOS_DP = 104f
    private const val LARGURA_DE_DUAS_COLUNAS_DP = 250
}
