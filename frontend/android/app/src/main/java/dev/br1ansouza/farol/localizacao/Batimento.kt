package dev.br1ansouza.farol.localizacao

/** Aparelhos parados dividem a mesma janela de uso do banco, mesmo com coletas desencontradas. */
internal object Batimento {
    private const val INTERVALO_MS = 30 * 60_000L

    fun esperaMs(agora: Long): Long = INTERVALO_MS - agora % INTERVALO_MS

    // Se o Android adiou o trabalho, a conferência periódica recupera o lote vencido.
    fun podeEsperar(estado: Estado, primeira: PosicaoNaFila, agora: Long): Boolean =
        estado == Estado.PARADO && primeira.estado == Estado.PARADO.nome &&
            agora - primeira.amostra.emMs in 0 until INTERVALO_MS
}
