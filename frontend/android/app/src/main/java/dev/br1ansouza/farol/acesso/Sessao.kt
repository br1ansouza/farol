package dev.br1ansouza.farol.acesso

import android.content.Context
import java.io.File
import dev.br1ansouza.farol.localizacao.Armazem
import dev.br1ansouza.farol.localizacao.Atuadores
import dev.br1ansouza.farol.localizacao.Fila

object Sessao {
    /** Apaga do aparelho tudo que o ligava ao grupo: coleta, fila, endereço e chave. */
    fun encerrar(context: Context) {
        val app = context.applicationContext
        Atuadores.desligarTudo(app)
        Fila.de(app).limpar()
        Armazem(app).esquecerGrupo()
        Credencial.apagar()
        File(app.cacheDir, "fotos").deleteRecursively()
    }
}
