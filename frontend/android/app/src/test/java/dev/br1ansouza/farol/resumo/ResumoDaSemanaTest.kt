package dev.br1ansouza.farol.resumo

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.time.Duration
import java.time.ZoneId
import java.time.ZonedDateTime

class ResumoDaSemanaTest {
    private val fuso = ZoneId.of("America/Sao_Paulo")

    private fun em(dia: Int, hora: Int, minuto: Int = 0) =
        ZonedDateTime.of(2026, 12, dia, hora, minuto, 0, 0, fuso)

    @Test
    fun `no meio da semana, falta ate domingo as 19`() {
        // 9 de dezembro de 2026 é quarta; o domingo seguinte é dia 13.
        assertEquals(Duration.ofDays(4).plusHours(7), ResumoDaSemana.ateODomingo(em(9, 12)))
    }

    @Test
    fun `no domingo antes das 19, e hoje mesmo`() {
        assertEquals(Duration.ofHours(1).plusMinutes(30), ResumoDaSemana.ateODomingo(em(13, 17, 30)))
    }

    @Test
    fun `no domingo depois das 19, fica para a outra semana`() {
        assertEquals(Duration.ofDays(7).minusMinutes(5), ResumoDaSemana.ateODomingo(em(13, 19, 5)))
    }

    @Test
    fun `semana sem viagem nao tem o que avisar`() {
        assertNull(ResumoDaSemana.texto(emptyList(), "eu"))
    }

    @Test
    fun `diz quanto a pessoa rodou e quanto o grupo rodou`() {
        val viagens = listOf(Viagem("eu", 12_300.0), Viagem("outra", 51_900.0), Viagem("eu", 800.0))

        assertEquals(
            "Você rodou 13,1 km. O grupo, 65,0 km em 3 viagens.",
            ResumoDaSemana.texto(viagens, "eu"),
        )
    }

    @Test
    fun `quem nao saiu do lugar ve so o grupo`() {
        assertEquals(
            "O grupo rodou 182 km em 1 viagem.",
            ResumoDaSemana.texto(listOf(Viagem("outra", 182_400.0)), "eu"),
        )
    }

    @Test
    fun `distancia curta em metros, longa sem casa decimal`() {
        assertEquals("850 m", ResumoDaSemana.distancia(857.0))
        assertEquals("6,4 km", ResumoDaSemana.distancia(6_400.0))
        assertEquals("182 km", ResumoDaSemana.distancia(182_400.0))
    }
}
