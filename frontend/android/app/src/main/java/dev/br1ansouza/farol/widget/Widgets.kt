package dev.br1ansouza.farol.widget

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.SharedPreferences
import androidx.core.content.edit
import androidx.work.Constraints
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequest
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import dev.br1ansouza.farol.acesso.Api
import dev.br1ansouza.farol.acesso.Sessao
import dev.br1ansouza.farol.localizacao.Armazem
import dev.br1ansouza.farol.localizacao.Remessa
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URLEncoder
import java.time.Instant
import java.time.ZoneId
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

enum class Tipo(val provedor: Class<out AppWidgetProvider>) {
    PESSOA(WidgetDaPessoa::class.java),
    GRUPO(WidgetDoGrupo::class.java),
    PERCURSOS(WidgetDePercursos::class.java),
}

/**
 * De onde os widgets tiram o que mostram, e quando.
 *
 * O widget não tem agenda própria de rede. O grupo é buscado de carona, em
 * dois momentos em que o aparelho já está acordado e o servidor já está com o
 * banco de pé: logo depois de uma remessa de posições que deu certo, e quando o
 * app sai da tela. Fora disso o widget só é redesenhado com o que está guardado.
 * Sem widget na tela inicial, nada daqui roda.
 */
object Widgets {
    private const val PREFERENCIAS = "farol_widgets"
    private const val ARQUIVO = "widgets/retrato.json"
    private const val TRABALHO = "primeiro_retrato_dos_widgets"

    // Em percurso a remessa sai a cada poucos segundos; o widget não precisa de tanto.
    private val ENTRE_REMESSAS_MS = TimeUnit.MINUTES.toMillis(15)
    private val AO_SAIR_DO_APP_MS = TimeUnit.MINUTES.toMillis(1)

    private val NOME_SEGURO = Regex("^[A-Za-z0-9_-]{1,64}$")
    private val fio = Executors.newSingleThreadExecutor { tarefa -> Thread(tarefa, "farol-widgets") }

    // Com o id do aparelho junto: retrato de uma entrada anterior no grupo não serve para a atual.
    @Volatile
    private var emMemoria: Pair<String, Retrato>? = null

    /** Chamado pela remessa de posições, na linha dela, com o aparelho ainda acordado. */
    fun aposRemessa(context: Context, resultado: Remessa.Resultado) {
        when (resultado) {
            Remessa.Resultado.ENVIADA -> renovar(context, ENTRE_REMESSAS_MS)
            // O aparelho foi removido do grupo: o que os widgets mostravam sai da tela.
            Remessa.Resultado.REMOVIDO -> redesenhar(context)
            else -> Unit
        }
    }

    /** O app saiu da tela: o widget passa a mostrar o mesmo que a pessoa acabou de ver. */
    fun aoSairDoApp(context: Context) {
        val app = context.applicationContext
        fio.execute { renovar(app, AO_SAIR_DO_APP_MS) }
    }

    /**
     * O primeiro widget acabou de ser posto na tela e pode não haver nada guardado.
     * Uma busca só, quando houver rede; não se repete.
     */
    fun buscarOPrimeiroRetrato(context: Context) {
        val app = context.applicationContext
        if (!Armazem(app).membro || retrato(app) != null) return
        val pedido = OneTimeWorkRequest.Builder(PrimeiroRetrato::class.java)
            .setConstraints(Constraints.Builder().setRequiredNetworkType(NetworkType.CONNECTED).build())
            .build()
        WorkManager.getInstance(app).enqueueUniqueWork(TRABALHO, ExistingWorkPolicy.KEEP, pedido)
    }

    /**
     * Busca o grupo e os percursos no servidor, guarda e redesenha. Não faz nada
     * sem widget na tela ou se a última busca foi há menos que `intervaloMs`.
     */
    @Synchronized
    fun renovar(context: Context, intervaloMs: Long) {
        val app = context.applicationContext
        val armazem = Armazem(app)
        val aparelho = armazem.idDoAparelho
        if (!armazem.membro || aparelho == null) {
            redesenhar(app)
            return
        }
        if (!haAlgum(app)) return

        val agora = Instant.now()
        if (!Quadro.vencido(retrato(app)?.buscadoEm?.toEpochMilli(), agora.toEpochMilli(), intervaloMs)) return

        val novo = try {
            buscar(app, agora)
        } catch (_: IOException) {
            null
        } catch (_: IllegalStateException) {
            // Saiu do grupo enquanto a busca era montada.
            null
        }
        if (novo != null) {
            baixarFotos(app, novo.pessoas)
            guardar(app, novo, aparelho)
        }
        // Também quando a busca falhou porque o aparelho foi removido: aí o desenho é o de quem está sem grupo.
        if (novo != null || !armazem.membro) redesenhar(app)
    }

    /** Redesenha todos os widgets com o que está guardado, sem rede. */
    fun redesenhar(context: Context) {
        val app = context.applicationContext
        if (!Armazem(app).membro) esquecer(app)
        val gerenciador = AppWidgetManager.getInstance(app)
        for (tipo in Tipo.entries) Desenho.desenhar(app, gerenciador, tipo, idsDe(app, gerenciador, tipo))
    }

    /** O retrato guardado. Nulo fora de grupo, antes da primeira busca ou se era de outra entrada no grupo. */
    fun retrato(context: Context): Retrato? {
        val aparelho = Armazem(context).idDoAparelho ?: return null
        emMemoria?.let { (dono, guardado) -> if (dono == aparelho) return guardado }
        val arquivo = arquivo(context)
        if (!arquivo.exists()) return null
        val lido = try {
            Retratos.ler(arquivo.readText(), aparelho)
        } catch (_: IOException) {
            null
        }
        emMemoria = lido?.let { aparelho to it }
        return lido
    }

    fun pessoaDo(context: Context, widgetId: Int): String? =
        preferencias(context).getString(chaveDaPessoa(widgetId), null)

    fun escolherPessoa(context: Context, widgetId: Int, aparelhoId: String) {
        preferencias(context).edit { putString(chaveDaPessoa(widgetId), aparelhoId) }
    }

    fun aoRemover(context: Context, widgetIds: IntArray) {
        preferencias(context).edit { widgetIds.forEach { remove(chaveDaPessoa(it)) } }
    }

    /** A foto de uma pessoa, no mesmo cache em disco que o app usa. Nulo para quem não tem foto. */
    fun arquivoDaFoto(context: Context, pessoa: Pessoa): File? {
        val hash = pessoa.fotoHash ?: return null
        // Os dois vêm do servidor e viram nome de arquivo.
        if (!NOME_SEGURO.matches(pessoa.id) || !NOME_SEGURO.matches(hash)) return null
        return File(File(context.cacheDir, "fotos"), "${pessoa.id}-$hash-pequena.webp")
    }

    private fun haAlgum(app: Context): Boolean {
        val gerenciador = AppWidgetManager.getInstance(app)
        return Tipo.entries.any { idsDe(app, gerenciador, it).isNotEmpty() }
    }

    private fun idsDe(app: Context, gerenciador: AppWidgetManager, tipo: Tipo): IntArray =
        gerenciador.getAppWidgetIds(ComponentName(app, tipo.provedor))

    private fun buscar(app: Context, agora: Instant): Retrato? {
        val grupo = Api.assinada(app, "GET", "/api/grupo")
        // O servidor não reconhece mais este aparelho: foi removido do grupo.
        if (grupo.status == HttpURLConnection.HTTP_UNAUTHORIZED) {
            Sessao.encerrar(app)
            return null
        }
        if (grupo.status != HttpURLConnection.HTTP_OK) return null

        val de = Quadro.inicioDeOntem(agora, ZoneId.systemDefault())
        val percursos = Api.assinada(app, "GET", "/api/percursos?de=${codificar(de)}&ate=${codificar(agora)}")
        if (percursos.status != HttpURLConnection.HTTP_OK) return null

        return Retratos.doServidor(grupo.corpo, percursos.corpo, agora)
    }

    /** Cada foto é baixada uma vez só: o nome do arquivo leva o hash do conteúdo. */
    private fun baixarFotos(app: Context, pessoas: List<Pessoa>) {
        for (pessoa in pessoas) {
            val arquivo = arquivoDaFoto(app, pessoa) ?: continue
            if (arquivo.exists()) continue
            val bytes = try {
                Api.bytesAssinados(app, "/api/aparelhos/${pessoa.id}/foto/pequena")
            } catch (_: IOException) {
                null
            } ?: continue
            val pasta = arquivo.parentFile ?: continue
            pasta.mkdirs()
            // Fotos antigas do mesmo aparelho não servem mais.
            pasta.listFiles { f -> f.name.startsWith("${pessoa.id}-") && f.name.endsWith("-pequena.webp") }
                ?.forEach { it.delete() }
            arquivo.writeBytes(bytes)
        }
    }

    private fun guardar(app: Context, retrato: Retrato, aparelhoId: String) {
        emMemoria = aparelhoId to retrato
        try {
            arquivo(app).apply { parentFile?.mkdirs() }.writeText(Retratos.escrever(retrato, aparelhoId))
        } catch (_: IOException) {
            // Sem espaço: o retrato vale enquanto o app estiver de pé e é buscado de novo depois.
        }
    }

    /** Saiu ou foi removido do grupo: nada do grupo fica guardado para os widgets. */
    private fun esquecer(app: Context) {
        emMemoria = null
        arquivo(app).delete()
        preferencias(app).edit { clear() }
    }

    private fun arquivo(context: Context) = File(context.filesDir, ARQUIVO)

    private fun preferencias(context: Context): SharedPreferences =
        context.applicationContext.getSharedPreferences(PREFERENCIAS, Context.MODE_PRIVATE)

    private fun chaveDaPessoa(widgetId: Int) = "pessoa_$widgetId"

    private fun codificar(instante: Instant) = URLEncoder.encode(instante.toString(), "UTF-8")

    class PrimeiroRetrato(context: Context, parametros: WorkerParameters) : Worker(context, parametros) {
        override fun doWork(): Result {
            renovar(applicationContext, intervaloMs = 0)
            return Result.success()
        }
    }
}
