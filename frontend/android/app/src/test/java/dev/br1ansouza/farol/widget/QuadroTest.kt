package dev.br1ansouza.farol.widget

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.time.ZoneId
import java.time.ZonedDateTime

class QuadroTest {
    private val fuso = ZoneId.of("America/Sao_Paulo")

    // Com milissegundo, como o servidor manda.
    private fun em(dia: Int, hora: Int, minuto: Int = 0): Instant =
        ZonedDateTime.of(2026, 12, dia, hora, minuto, 7, 123_000_000, fuso).toInstant()

    private val agora = em(16, 15, 30)

    private fun leitura(
        movimento: Movimento = Movimento.PARADO,
        velocidadeMs: Double? = null,
        bateria: Int? = 82,
        vistoEm: Instant = em(16, 15, 5),
        desde: Instant = em(16, 14, 20),
        lugar: String? = "Casa",
    ) = Leitura(movimento, velocidadeMs, bateria, vistoEm, desde, lugar)

    private fun pessoa(
        id: String = "a",
        nome: String = "Ana",
        leitura: Leitura? = leitura(),
        pausado: Boolean = false,
        este: Boolean = false,
    ) = Pessoa(id, nome, null, pausado, este, leitura)

    private fun percurso(inicioEm: Instant, metros: Double, aparelhoId: String = "a", origem: String? = null, destino: String? = null) =
        Percurso(aparelhoId, inicioEm, origem, destino, 23 * 60, metros)

    @Test
    fun `parada em um lugar diz o lugar, desde quando, a bateria e a hora da ultima noticia`() {
        assertEquals(
            CartaoDaPessoa("Em Casa", "desde 14:20", "82%", "Visto às 15:05"),
            Quadro.cartaoDaPessoa(pessoa(), agora, fuso),
        )
    }

    @Test
    fun `parada fora de lugar conhecido e so parado`() {
        assertEquals("Parado", Quadro.cartaoDaPessoa(pessoa(leitura = leitura(lugar = null)), agora, fuso).titulo)
    }

    @Test
    fun `em veiculo diz a velocidade em km por hora`() {
        val cartao = Quadro.cartaoDaPessoa(
            pessoa(leitura = leitura(Movimento.EM_VEICULO, velocidadeMs = 17.2, lugar = null, desde = em(16, 15, 0))),
            agora,
            fuso,
        )
        assertEquals("Em movimento", cartao.titulo)
        assertEquals("62 km/h · desde 15:00", cartao.detalhe)
    }

    @Test
    fun `em veiculo sem velocidade lida nao inventa numero`() {
        val cartao = Quadro.cartaoDaPessoa(pessoa(leitura = leitura(Movimento.EM_VEICULO, lugar = null)), agora, fuso)
        assertEquals("desde 14:20", cartao.detalhe)
    }

    @Test
    fun `andando dentro de um lugar diz o lugar`() {
        assertEquals("Andando em Casa", Quadro.cartaoDaPessoa(pessoa(leitura = leitura(Movimento.ANDANDO)), agora, fuso).titulo)
    }

    @Test
    fun `mais de tres horas sem noticia vira sem sinal, sem bateria velha`() {
        val cartao = Quadro.cartaoDaPessoa(pessoa(leitura = leitura(vistoEm = em(16, 11, 2))), agora, fuso)
        assertEquals(CartaoDaPessoa("Sem sinal", "Visto às 11:02 em Casa", null, null), cartao)
    }

    @Test
    fun `tres horas exatas ainda nao e sem sinal`() {
        assertFalse(Quadro.semSinal(leitura(vistoEm = agora.minusSeconds(3 * 3600)), agora))
        assertTrue(Quadro.semSinal(leitura(vistoEm = agora.minusSeconds(3 * 3600 + 1)), agora))
    }

    @Test
    fun `quem pausou nao aparece como parado em casa`() {
        val cartao = Quadro.cartaoDaPessoa(pessoa(pausado = true), agora, fuso)
        assertEquals(CartaoDaPessoa("Pausado", "Última posição às 15:05", null, null), cartao)
    }

    @Test
    fun `quem ainda nao enviou posicao tem aviso proprio`() {
        assertEquals("Sem posição ainda", Quadro.cartaoDaPessoa(pessoa(leitura = null), agora, fuso).titulo)
        assertEquals("Sem posição ainda", Quadro.linha(pessoa(leitura = null), agora, fuso))
    }

    @Test
    fun `o tempo aparece como hora do relogio, ontem ou dias`() {
        assertEquals("desde 00:05", Quadro.desde(em(16, 0, 5), agora, fuso))
        assertEquals("desde ontem, 23:50", Quadro.desde(em(15, 23, 50), agora, fuso))
        assertEquals("há 2 dias", Quadro.desde(em(14, 23, 50), agora, fuso))
        assertEquals("às 15:05", Quadro.quando(em(16, 15, 5), agora, fuso))
        assertEquals("ontem, 08:00", Quadro.quando(em(15, 8), agora, fuso))
        assertEquals("há 9 dias", Quadro.quando(em(7, 8), agora, fuso))
    }

    @Test
    fun `ontem e o dia do calendario, nao 24 horas atras`() {
        // 23:50 de ontem, visto à 00:10 de hoje: vinte minutos atrás, mas ontem.
        assertEquals("desde ontem, 23:50", Quadro.desde(em(15, 23, 50), em(16, 0, 10), fuso))
    }

    @Test
    fun `relogio do aparelho atrasado nao gera dia negativo`() {
        assertEquals("desde 09:00", Quadro.desde(em(17, 9), agora, fuso))
    }

    @Test
    fun `a linha do grupo resume cada situacao`() {
        assertEquals("Em Casa desde 14:20", Quadro.linha(pessoa(), agora, fuso))
        assertEquals("Parado desde 14:20", Quadro.linha(pessoa(leitura = leitura(lugar = null)), agora, fuso))
        assertEquals(
            "62 km/h desde 14:20",
            Quadro.linha(pessoa(leitura = leitura(Movimento.EM_VEICULO, velocidadeMs = 17.2)), agora, fuso),
        )
        assertEquals("Em movimento desde 14:20", Quadro.linha(pessoa(leitura = leitura(Movimento.EM_VEICULO)), agora, fuso))
        assertEquals("Andando em Casa", Quadro.linha(pessoa(leitura = leitura(Movimento.ANDANDO)), agora, fuso))
        assertEquals("Pausado", Quadro.linha(pessoa(pausado = true), agora, fuso))
        assertEquals(
            "Sem sinal · ontem, 22:10",
            Quadro.linha(pessoa(leitura = leitura(vistoEm = em(15, 22, 10))), agora, fuso),
        )
        assertEquals("Sem sinal · 11:02", Quadro.linha(pessoa(leitura = leitura(vistoEm = em(16, 11, 2))), agora, fuso))
    }

    @Test
    fun `a inicial aceita emoji e nome vazio`() {
        assertEquals("A", Quadro.inicial("  ana"))
        assertEquals("É", Quadro.inicial("érica"))
        assertEquals("🏍️", Quadro.inicial("🏍️ Moto"))
        assertEquals("?", Quadro.inicial("   "))
    }

    @Test
    fun `sem escolha, o widget mostra a primeira pessoa que nao e este aparelho`() {
        val pessoas = listOf(pessoa("eu", este = true), pessoa("a"), pessoa("b"))
        assertEquals("a", Quadro.escolhida(pessoas, null)?.id)
        assertEquals("b", Quadro.escolhida(pessoas, "b")?.id)
        assertEquals("eu", Quadro.escolhida(listOf(pessoa("eu", este = true)), null)?.id)
    }

    @Test
    fun `pessoa escolhida que saiu do grupo nao e trocada por outra`() {
        assertNull(Quadro.escolhida(listOf(pessoa("a")), "saiu"))
    }

    @Test
    fun `no grupo de dois por dois cabem tres pessoas, este aparelho por ultimo`() {
        val pessoas = listOf(pessoa("eu", este = true), pessoa("a"), pessoa("b"))
        val distribuicao = Quadro.distribuir(pessoas, larguraDp = 160, alturaDp = 160, escalaDaFonte = 1f)
        assertEquals(listOf(listOf("a", "b", "eu")), distribuicao.colunas.map { coluna -> coluna.map { it.id } })
        assertEquals(0, distribuicao.ocultas)
    }

    @Test
    fun `quem nao cabe e contado, e o aviso tira espaco de uma linha`() {
        val pessoas = List(6) { pessoa("p$it") }
        val distribuicao = Quadro.distribuir(pessoas, larguraDp = 160, alturaDp = 160, escalaDaFonte = 1f)
        assertEquals(2, distribuicao.colunas.single().size)
        assertEquals(4, distribuicao.ocultas)
    }

    @Test
    fun `largo, o grupo vira duas colunas`() {
        val pessoas = List(5) { pessoa("p$it") }
        val distribuicao = Quadro.distribuir(pessoas, larguraDp = 330, alturaDp = 160, escalaDaFonte = 1f)
        assertEquals(listOf(3, 2), distribuicao.colunas.map { it.size })
        assertEquals(0, distribuicao.ocultas)
    }

    @Test
    fun `fonte grande diminui quantas pessoas cabem, mas sempre cabe uma`() {
        val pessoas = List(3) { pessoa("p$it") }
        assertEquals(1, Quadro.distribuir(pessoas, 160, 160, 2f).colunas.single().size)
        assertEquals(1, Quadro.distribuir(pessoas, 110, 40, 2f).colunas.single().size)
    }

    @Test
    fun `grupo sem ninguem nao quebra`() {
        assertEquals(Distribuicao(emptyList(), 0), Quadro.distribuir(emptyList(), 160, 160, 1f))
    }

    @Test
    fun `percursos de hoje somam so os da pessoa e so os de hoje`() {
        val percursos = listOf(
            percurso(em(15, 18, 5), 9_000.0, origem = "Trabalho", destino = "Casa"),
            percurso(em(16, 8, 40), 12_400.0, origem = "Casa", destino = "Trabalho"),
            percurso(em(16, 12, 10), 29_900.0),
            percurso(em(16, 9, 0), 50_000.0, aparelhoId = "outro"),
        )
        assertEquals(
            CartaoDePercursos("42,3 km", "hoje · 2 viagens", "Último percurso", "12:10 · 23 min · 29,9 km"),
            Quadro.cartaoDePercursos(percursos, "a", agora, fuso),
        )
    }

    @Test
    fun `sem viagem hoje, mostra a ultima de ontem`() {
        val percursos = listOf(percurso(em(15, 18, 5), 9_000.0, origem = "Trabalho", destino = "Casa"))
        assertEquals(
            CartaoDePercursos("0 km", "sem viagens hoje", "Trabalho → Casa", "ontem, 18:05 · 23 min · 9,0 km"),
            Quadro.cartaoDePercursos(percursos, "a", agora, fuso),
        )
    }

    @Test
    fun `sem percurso nenhum, nao ha ultimo`() {
        assertEquals(
            CartaoDePercursos("0 km", "sem viagens hoje", null, null),
            Quadro.cartaoDePercursos(emptyList(), "a", agora, fuso),
        )
    }

    @Test
    fun `uma viagem fica no singular`() {
        val cartao = Quadro.cartaoDePercursos(listOf(percurso(em(16, 8, 40), 850.0)), "a", agora, fuso)
        assertEquals("850 m", cartao.titulo)
        assertEquals("hoje · 1 viagem", cartao.detalhe)
    }

    @Test
    fun `trajeto usa os lugares que houver`() {
        assertEquals("Casa → Trabalho", Quadro.trajeto("Casa", "Trabalho"))
        assertEquals("Saiu de Casa", Quadro.trajeto("Casa", null))
        assertEquals("Chegou em Casa", Quadro.trajeto(null, "Casa"))
    }

    @Test
    fun `duracao em minutos e horas`() {
        assertEquals("1 min", Quadro.duracao(10))
        assertEquals("23 min", Quadro.duracao(23 * 60))
        assertEquals("1 h", Quadro.duracao(3_600))
        assertEquals("1 h 5 min", Quadro.duracao(3_900))
    }

    @Test
    fun `os percursos sao pedidos a partir do comeco de ontem na hora local`() {
        assertEquals(ZonedDateTime.of(2026, 12, 15, 0, 0, 0, 0, fuso).toInstant(), Quadro.inicioDeOntem(agora, fuso))
    }

    @Test
    fun `a busca no servidor respeita o intervalo e nao trava com relogio atrasado`() {
        val quinzeMin = 15 * 60_000L
        assertTrue(Quadro.vencido(null, 1_000_000, quinzeMin))
        assertFalse(Quadro.vencido(1_000_000, 1_000_000 + quinzeMin - 1, quinzeMin))
        assertTrue(Quadro.vencido(1_000_000, 1_000_000 + quinzeMin, quinzeMin))
        assertTrue(Quadro.vencido(1_000_000, 999_999, quinzeMin))
    }

    @Test
    fun `o que nao cabe na altura sai inteiro em vez de ser cortado`() {
        assertTrue(Quadro.cabeAHoraDaLeitura(160, 1f))
        assertFalse(Quadro.cabeAHoraDaLeitura(160, 1.3f))
        assertTrue(Quadro.cabeOUltimoPercurso(160, 1f))
        assertFalse(Quadro.cabeOUltimoPercurso(160, 1.3f))
    }

    @Test
    fun `dois por dois fica empilhado, com uma vinheta entre a foto e a bateria`() {
        // Medida do Pixel Launcher.
        assertEquals(Arranjo(Formato.QUADRADO, Pista.MINI), Quadro.arranjo(179, 210, 1f))
    }

    @Test
    fun `dois por dois estreito ou com fonte grande fica sem pista`() {
        assertEquals(Arranjo(Formato.QUADRADO, Pista.NENHUMA), Quadro.arranjo(150, 210, 1f))
        assertEquals(Arranjo(Formato.QUADRADO, Pista.NENHUMA), Quadro.arranjo(179, 210, 1.5f))
    }

    @Test
    fun `quatro por dois fica lado a lado, com a pista alta`() {
        assertEquals(Arranjo(Formato.LARGO, Pista.ALTA), Quadro.arranjo(380, 210, 1f))
        assertEquals(Arranjo(Formato.LARGO, Pista.ALTA), Quadro.arranjo(280, 210, 1.3f))
    }

    @Test
    fun `uma linha de altura vira faixa, com a pista baixa se for larga`() {
        assertEquals(Arranjo(Formato.FAIXA, Pista.BAIXA), Quadro.arranjo(380, 97, 1f))
        assertEquals(Arranjo(Formato.FAIXA, Pista.BAIXA), Quadro.arranjo(280, 97, 1f))
        // Tela deitada.
        assertEquals(Arranjo(Formato.FAIXA, Pista.BAIXA), Quadro.arranjo(380, 108, 1f))
    }

    @Test
    fun `faixa estreita nao tem pista`() {
        assertEquals(Arranjo(Formato.FAIXA, Pista.NENHUMA), Quadro.arranjo(179, 97, 1f))
    }

    @Test
    fun `fonte grande em celula baixa tambem vira faixa`() {
        assertEquals(Formato.QUADRADO, Quadro.arranjo(160, 140, 1f).formato)
        assertEquals(Formato.FAIXA, Quadro.arranjo(160, 140, 1.5f).formato)
    }

    @Test
    fun `o nome sai da faixa com fonte grande`() {
        assertTrue(Quadro.cabeONomeNaFaixa(97, 1f))
        assertFalse(Quadro.cabeONomeNaFaixa(97, 1.3f))
    }

    @Test
    fun `a cena ocupa a largura do lado direito e nunca passa da altura do widget`() {
        // 4x1: (380 - 64) * 0,55 de largura, na proporção do friso.
        assertEquals(72, Quadro.alturaDaCenaDp(380, 97, Pista.BAIXA))
        // 4x2: (380 - 12) * 0,54 de largura, na proporção da cena alta.
        assertEquals(166, Quadro.alturaDaCenaDp(380, 210, Pista.ALTA))
        assertEquals(120, Quadro.alturaDaCenaDp(380, 120, Pista.ALTA))
        assertEquals(0, Quadro.alturaDaCenaDp(179, 210, Pista.MINI))
    }

    @Test
    fun `cada situacao atual tem a sua cena`() {
        assertEquals(Cena.VEICULO, Quadro.cena(pessoa(leitura = leitura(Movimento.EM_VEICULO, lugar = null)), agora))
        assertEquals(Cena.A_PE, Quadro.cena(pessoa(leitura = leitura(Movimento.ANDANDO)), agora))
        assertEquals(Cena.CASA, Quadro.cena(pessoa(), agora))
        assertEquals(Cena.LUGAR, Quadro.cena(pessoa(leitura = leitura(lugar = "Trabalho")), agora))
    }

    @Test
    fun `a casinha vale para qualquer lugar chamado de casa`() {
        for (nome in listOf("casa", "Casa da Ana", " Minha CASA ", "Lar")) {
            assertEquals(nome, Cena.CASA, Quadro.cena(pessoa(leitura = leitura(lugar = nome)), agora))
        }
        for (nome in listOf("Casamento", "Escola", "Trabalho")) {
            assertEquals(nome, Cena.LUGAR, Quadro.cena(pessoa(leitura = leitura(lugar = nome)), agora))
        }
    }

    @Test
    fun `parado fora de lugar, pausado e sem sinal ficam com a paisagem parada`() {
        assertEquals(Cena.PARADA, Quadro.cena(pessoa(leitura = leitura(lugar = null)), agora))
        assertEquals(Cena.PARADA, Quadro.cena(pessoa(pausado = true), agora))
        assertEquals(Cena.PARADA, Quadro.cena(pessoa(leitura = leitura(Movimento.EM_VEICULO, vistoEm = em(16, 11, 2))), agora))
    }

    @Test
    fun `quem ainda nao enviou posicao nao tem cena`() {
        assertEquals(Cena.NENHUMA, Quadro.cena(pessoa(leitura = null), agora))
    }

    @Test
    fun `a cena so se mexe se tiver movimento e se o sistema nao removeu as animacoes`() {
        assertTrue(Quadro.cenaSeMexe(Cena.CASA, 1f))
        assertTrue(Quadro.cenaSeMexe(Cena.VEICULO, 0.5f))
        assertFalse(Quadro.cenaSeMexe(Cena.VEICULO, 0f))
        assertFalse(Quadro.cenaSeMexe(Cena.PARADA, 1f))
        assertFalse(Quadro.cenaSeMexe(Cena.NENHUMA, 1f))
    }
}
