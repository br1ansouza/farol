package dev.br1ansouza.farol.acesso

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.webkit.WebStorage
import java.io.File
import dev.br1ansouza.farol.localizacao.Armazem
import dev.br1ansouza.farol.localizacao.Atuadores
import dev.br1ansouza.farol.localizacao.Fila
import dev.br1ansouza.farol.recados.Recados
import dev.br1ansouza.farol.resumo.ResumoDaSemana

object Sessao {
    /** Apaga do aparelho tudo que o ligava ao grupo: coleta, fila, endereço e chave. */
    fun encerrar(context: Context) {
        val app = context.applicationContext
        Atuadores.desligarTudo(app)
        Recados.cancelar(app)
        ResumoDaSemana.cancelar(app)
        Fila.de(app).limpar()
        Armazem(app).esquecerGrupo()
        Credencial.apagar()
        File(app.cacheDir, "fotos").deleteRecursively()
        // O último estado do grupo fica em cache na WebView; sai junto.
        Handler(Looper.getMainLooper()).post { WebStorage.getInstance().deleteAllData() }
    }
}
