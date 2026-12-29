package dev.br1ansouza.farol.localizacao

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class BatimentoTest {
    private val minuto = 60_000L
    private val leitura = PosicaoNaFila("a", Amostra(0.0, 0.0, 10f, null, null, minuto), Estado.PARADO.nome, 80)

    @Test
    fun `aparelhos com leituras em minutos diferentes agendam para a mesma meia hora`() {
        for (m in 0L..59L) {
            val agora = m * minuto
            assertEquals((if (m < 30) 30 else 60) * minuto, agora + Batimento.esperaMs(agora))
        }
    }

    @Test
    fun `vigia so espera por batimento recente com aparelho parado`() {
        assertTrue(Batimento.podeEsperar(Estado.PARADO, leitura, 16 * minuto))
        assertFalse(Batimento.podeEsperar(Estado.PARADO, leitura, 31 * minuto))
        assertFalse(Batimento.podeEsperar(Estado.PARADO, leitura, 0))
        assertFalse(Batimento.podeEsperar(Estado.ANDANDO, leitura, 2 * minuto))
        val viagem = leitura.copy(estado = Estado.EM_VEICULO.nome)
        assertFalse(Batimento.podeEsperar(Estado.PARADO, viagem, 2 * minuto))
    }
}
