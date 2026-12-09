package dev.br1ansouza.farol.localizacao

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class MaquinaDeEstadosTest {
    private val maquina = MaquinaDeEstados()

    // Coordenadas inventadas, no meio do Atlântico. 0,001 grau de latitude ≈ 111 m.
    private val lat0 = -30.5
    private val lon0 = -20.25

    private fun amostra(
        emMin: Double,
        metrosAoNorte: Double = 0.0,
        velocidade: Float? = 0f,
        precisao: Float = 10f,
    ) = Amostra(
        lat = lat0 + metrosAoNorte / 111_000.0,
        lon = lon0,
        precisaoM = precisao,
        velocidadeMs = velocidade,
        rumoGraus = null,
        emMs = (emMin * 60_000).toLong(),
    )

    private fun rodar(inicial: Situacao, vararg eventos: Evento): Pair<Situacao, List<Efeito>> {
        var situacao = inicial
        val efeitos = mutableListOf<Efeito>()
        for (evento in eventos) {
            val resultado = maquina.aplicar(situacao, evento)
            situacao = resultado.situacao
            efeitos += resultado.efeitos
        }
        return situacao to efeitos
    }

    private fun posicao(a: Amostra) = Evento.NovaPosicao(a)

    private val paradoComCerca: Situacao
        get() = rodar(Situacao(), posicao(amostra(0.0))).first

    @Test
    fun `primeira posicao parado arma a cerca e nao liga gps`() {
        val (situacao, efeitos) = rodar(Situacao(), posicao(amostra(0.0)))

        assertEquals(Estado.PARADO, situacao.estado)
        assertEquals(Coleta.BATIMENTO, situacao.coleta)
        assertTrue(efeitos.any { it is Efeito.ArmarCerca })
        assertFalse(efeitos.any { it is Efeito.Coletar })
    }

    @Test
    fun `parado dentro da cerca continua sem gps`() {
        val (situacao, efeitos) = rodar(paradoComCerca, posicao(amostra(30.0, metrosAoNorte = 40.0)))

        assertEquals(Estado.PARADO, situacao.estado)
        assertEquals(listOf<Efeito>(Efeito.Gravar(amostra(30.0, metrosAoNorte = 40.0), Estado.PARADO)), efeitos)
    }

    @Test
    fun `entrar em veiculo liga alta precisao desarma a cerca e avisa na hora`() {
        val (situacao, efeitos) = rodar(paradoComCerca, Evento.MudouAtividade(Atividade.EM_VEICULO, 60_000))

        assertEquals(Estado.EM_VEICULO, situacao.estado)
        assertNull(situacao.cerca)
        assertEquals(
            listOf(Efeito.DesarmarCerca, Efeito.Coletar(Coleta.ALTA_PRECISAO), Efeito.EnviarAgora),
            efeitos,
        )
    }

    @Test
    fun `sair da cerca passa para andando com coleta balanceada`() {
        val (situacao, efeitos) = rodar(paradoComCerca, Evento.SaiuDaCerca(60_000))

        assertEquals(Estado.ANDANDO, situacao.estado)
        assertTrue(Efeito.Coletar(Coleta.BALANCEADA) in efeitos)
    }

    @Test
    fun `andar dentro da cerca nao liga coleta`() {
        val (situacao, efeitos) = rodar(paradoComCerca, Evento.MudouAtividade(Atividade.A_PE, 60_000))

        assertEquals(Estado.PARADO, situacao.estado)
        assertTrue(efeitos.isEmpty())
    }

    @Test
    fun `batimento fora da cerca vale como saida`() {
        val (situacao, _) = rodar(paradoComCerca, posicao(amostra(30.0, metrosAoNorte = 400.0)))

        assertEquals(Estado.ANDANDO, situacao.estado)
    }

    @Test
    fun `andando so vira veiculo com velocidade alta em amostras seguidas`() {
        val andando = rodar(paradoComCerca, Evento.SaiuDaCerca(60_000)).first

        val (umPico, _) = rodar(
            andando,
            posicao(amostra(2.0, 300.0, velocidade = 12f)),
            posicao(amostra(4.0, 500.0, velocidade = 1.4f)),
            posicao(amostra(6.0, 700.0, velocidade = 12f)),
        )
        assertEquals(Estado.ANDANDO, umPico.estado)

        val (sustentado, _) = rodar(
            andando,
            posicao(amostra(2.0, 300.0, velocidade = 12f)),
            posicao(amostra(4.0, 2000.0, velocidade = 14f)),
        )
        assertEquals(Estado.EM_VEICULO, sustentado.estado)
    }

    @Test
    fun `leitura de rede sem velocidade vira veiculo pelo deslocamento`() {
        val andando = rodar(paradoComCerca, Evento.SaiuDaCerca(60_000)).first

        // A primeira leitura depois da cerca só dá a referência; a segunda mostra
        // 900 m em um minuto e meio, 36 km/h.
        val (situacao, efeitos) = rodar(
            andando,
            posicao(amostra(2.0, 300.0, velocidade = null, precisao = 40f)),
            posicao(amostra(3.5, 1200.0, velocidade = null, precisao = 40f)),
        )

        assertEquals(Estado.EM_VEICULO, situacao.estado)
        assertTrue(Efeito.Coletar(Coleta.ALTA_PRECISAO) in efeitos)
    }

    @Test
    fun `caminhada sem velocidade na leitura continua andando`() {
        val andando = rodar(paradoComCerca, Evento.SaiuDaCerca(60_000)).first

        val (situacao, _) = rodar(
            andando,
            posicao(amostra(2.0, 200.0, velocidade = null, precisao = 30f)),
            posicao(amostra(4.0, 360.0, velocidade = null, precisao = 30f)),
            posicao(amostra(6.0, 520.0, velocidade = null, precisao = 30f)),
        )

        assertEquals(Estado.ANDANDO, situacao.estado)
    }

    @Test
    fun `salto dentro da margem de erro ou em poucos segundos nao vira veiculo`() {
        val andando = rodar(paradoComCerca, Evento.SaiuDaCerca(60_000)).first

        // 150 m em 15 s seriam 36 km/h, mas cabem na margem de erro das duas leituras.
        val (naMargem, _) = rodar(
            andando,
            posicao(amostra(2.0, 300.0, velocidade = null, precisao = 90f)),
            posicao(amostra(2.6, 450.0, velocidade = null, precisao = 90f)),
        )
        assertEquals(Estado.ANDANDO, naMargem.estado)

        // 400 m em 10 s: intervalo curto demais para confiar na média.
        val (curto, _) = rodar(
            andando,
            posicao(amostra(2.0, 300.0, velocidade = null)),
            posicao(amostra(2.0 + 10.0 / 60, 700.0, velocidade = null)),
        )
        assertEquals(Estado.ANDANDO, curto.estado)
    }

    @Test
    fun `semaforo nao encerra o percurso`() {
        val emVeiculo = rodar(paradoComCerca, Evento.MudouAtividade(Atividade.EM_VEICULO, 0)).first

        val (situacao, _) = rodar(
            emVeiculo,
            posicao(amostra(1.0, 1000.0, velocidade = 15f)),
            posicao(amostra(1.5, 1200.0, velocidade = 0f)),
            Evento.MudouAtividade(Atividade.PARADO, 100_000),
            posicao(amostra(3.0, 1200.0, velocidade = 0f)),
            posicao(amostra(3.5, 1500.0, velocidade = 12f)),
        )

        assertEquals(Estado.EM_VEICULO, situacao.estado)
    }

    @Test
    fun `parado no mesmo lugar pelo tempo configurado encerra o percurso e arma cerca nova`() {
        val emVeiculo = rodar(paradoComCerca, Evento.MudouAtividade(Atividade.EM_VEICULO, 0)).first

        val (situacao, efeitos) = rodar(
            emVeiculo,
            posicao(amostra(10.0, 5000.0, velocidade = 15f)),
            posicao(amostra(11.0, 5200.0, velocidade = 0f)),
            posicao(amostra(13.0, 5210.0, velocidade = 0.2f)),
            posicao(amostra(15.0, 5205.0, velocidade = 0f)),
        )

        assertEquals(Estado.PARADO, situacao.estado)
        val cerca = assertNotNullE(situacao.cerca)
        assertEquals(amostra(15.0, 5205.0).lat, cerca.lat, 1e-9)
        assertEquals(
            listOf(Efeito.ArmarCerca(cerca), Efeito.Coletar(Coleta.BATIMENTO), Efeito.EnviarAgora),
            efeitos.takeLast(3),
        )
    }

    @Test
    fun `descer do veiculo e sair andando encerra o percurso`() {
        val emVeiculo = rodar(paradoComCerca, Evento.MudouAtividade(Atividade.EM_VEICULO, 0)).first

        val (situacao, efeitos) = rodar(emVeiculo, Evento.MudouAtividade(Atividade.A_PE, 600_000))

        assertEquals(Estado.ANDANDO, situacao.estado)
        assertTrue(Efeito.Coletar(Coleta.BALANCEADA) in efeitos)
    }

    @Test
    fun `leitura imprecisa e ignorada`() {
        val (situacao, efeitos) = rodar(paradoComCerca, posicao(amostra(30.0, 5000.0, precisao = 800f)))

        assertEquals(Estado.PARADO, situacao.estado)
        assertTrue(efeitos.isEmpty())
    }

    @Test
    fun `bateria baixa corta o gps mesmo em percurso e volta com folga`() {
        val emVeiculo = rodar(paradoComCerca, Evento.MudouAtividade(Atividade.EM_VEICULO, 0)).first

        val (economia, efeitosEconomia) = rodar(emVeiculo, Evento.Bateria(10))
        assertEquals(Estado.EM_VEICULO, economia.estado)
        assertEquals(listOf<Efeito>(Efeito.Coletar(Coleta.BATIMENTO)), efeitosEconomia)

        val (noLimite, efeitosLimite) = rodar(economia, Evento.Bateria(12))
        assertTrue(noLimite.economia)
        assertTrue(efeitosLimite.isEmpty())

        val (normal, efeitosNormal) = rodar(noLimite, Evento.Bateria(15))
        assertFalse(normal.economia)
        assertEquals(listOf<Efeito>(Efeito.Coletar(Coleta.ALTA_PRECISAO)), efeitosNormal)
    }

    @Test
    fun `toda posicao aceita e gravada com o estado ja atualizado`() {
        val andando = rodar(paradoComCerca, Evento.SaiuDaCerca(60_000)).first

        val (_, efeitos) = rodar(
            andando,
            posicao(amostra(2.0, 300.0, velocidade = 12f)),
            posicao(amostra(4.0, 2000.0, velocidade = 14f)),
        )

        assertEquals(
            listOf(Estado.ANDANDO, Estado.EM_VEICULO),
            efeitos.filterIsInstance<Efeito.Gravar>().map { it.estado },
        )
    }

    @Test
    fun `distancia entre dois pontos`() {
        val metros = MaquinaDeEstados.distanciaM(lat0, lon0, lat0 + 0.001, lon0)

        assertEquals(111.2, metros, 0.5)
    }

    private fun <T> assertNotNullE(valor: T?): T {
        assertNotNull(valor)
        return valor!!
    }
}
