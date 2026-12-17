package dev.br1ansouza.farol.widget

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test
import java.time.Instant

class RetratosTest {
    private val buscadoEm = Instant.parse("2026-12-16T18:30:00.250Z")

    // No formato que o servidor manda: horário com microssegundo, campos nulos presentes.
    private val grupo = """
        {"nome":"Casa","trancado":false,"aceita_novos":true,"tranca_sozinho_em":"2026-12-20T00:00:00Z",
         "aparelhos":[
          {"id":"a1","nome":"Ana","foto_hash":"abc123","pausado":false,"este":false,"entrou_em":"2026-12-07T12:00:00Z",
           "estado":{"lat":-27.5,"lon":-48.5,"precisao_m":12.0,"velocidade_ms":17.2,"estado":"em_veiculo",
                     "bateria":82,"visto_em":"2026-12-16T18:05:07.123456Z","desde":"2026-12-16T18:00:00.000001Z","lugar":null}},
          {"id":"b2","nome":"Bia","foto_hash":null,"pausado":true,"este":true,"entrou_em":"2026-12-07T12:00:00Z","estado":null}
         ]}
    """.trimIndent()

    private val percursos = """
        {"percursos":[{"id":"p1","aparelho_id":"a1","aparelho":"Ana","inicio_em":"2026-12-16T11:40:00.500Z",
          "fim_em":"2026-12-16T12:03:00Z","origem":"Casa","destino":null,"duracao_s":1380,"distancia_m":12400.5,
          "velocidade_media_ms":9.0,"velocidade_maxima_ms":null,"modo":"veiculo","parado_s":0}]}
    """.trimIndent()

    @Test
    fun `le a resposta do servidor com microssegundo e campos nulos`() {
        val retrato = Retratos.doServidor(grupo, percursos, buscadoEm)!!

        assertEquals(
            Pessoa(
                "a1",
                "Ana",
                "abc123",
                pausado = false,
                este = false,
                leitura = Leitura(
                    Movimento.EM_VEICULO,
                    17.2,
                    82,
                    Instant.parse("2026-12-16T18:05:07.123456Z"),
                    Instant.parse("2026-12-16T18:00:00.000001Z"),
                    null,
                ),
            ),
            retrato.pessoas[0],
        )
        assertEquals(Pessoa("b2", "Bia", null, pausado = true, este = true, leitura = null), retrato.pessoas[1])
        assertEquals(
            listOf(Percurso("a1", Instant.parse("2026-12-16T11:40:00.500Z"), "Casa", null, 1380, 12400.5)),
            retrato.percursos,
        )
    }

    @Test
    fun `o que fica guardado volta igual`() {
        val retrato = Retratos.doServidor(grupo, percursos, buscadoEm)!!
        assertEquals(retrato, Retratos.ler(Retratos.escrever(retrato, "b2"), "b2"))
    }

    @Test
    fun `a coordenada nao e gravada no aparelho`() {
        val guardado = Retratos.escrever(Retratos.doServidor(grupo, percursos, buscadoEm)!!, "b2")
        assertFalse(guardado.contains("lat"))
        assertFalse(guardado.contains("lon"))
        assertFalse(guardado.contains("-27.5"))
        assertFalse(guardado.contains("-48.5"))
    }

    @Test
    fun `retrato de outra entrada no grupo nao e aproveitado`() {
        val guardado = Retratos.escrever(Retratos.doServidor(grupo, percursos, buscadoEm)!!, "b2")
        assertNotNull(Retratos.ler(guardado, "b2"))
        assertNull(Retratos.ler(guardado, "outro"))
    }

    @Test
    fun `resposta fora do formato nao vira retrato`() {
        assertNull(Retratos.doServidor("<html>", percursos, buscadoEm))
        assertNull(Retratos.doServidor("{}", percursos, buscadoEm))
        assertNull(Retratos.doServidor(grupo, """{"percursos":[{"aparelho_id":"a1"}]}""", buscadoEm))
        assertNull(Retratos.doServidor(grupo.replace("em_veiculo", "voando"), percursos, buscadoEm))
        assertNull(Retratos.doServidor(grupo.replace("2026-12-16T18:05:07.123456Z", "ontem"), percursos, buscadoEm))
        assertNull(Retratos.ler("", "b2"))
    }
}
