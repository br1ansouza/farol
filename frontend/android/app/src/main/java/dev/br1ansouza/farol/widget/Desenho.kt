package dev.br1ansouza.farol.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Shader
import android.view.View
import android.widget.RemoteViews
import androidx.core.graphics.createBitmap
import dev.br1ansouza.farol.MainActivity
import dev.br1ansouza.farol.R
import dev.br1ansouza.farol.localizacao.Armazem
import java.time.Instant
import java.time.ZoneId

/** Monta o que o launcher mostra. O que dizer vem do [Quadro]; aqui é só pôr no lugar. */
internal object Desenho {
    // O que o launcher informa quando ainda não mediu o widget: um quadro de 2x2.
    private const val LADO_PADRAO_DP = 110

    private const val ROSTO_DP = 40
    const val ROSTO_DA_LINHA_DP = 28
    private const val ROSTO_PEQUENO_DP = 24

    private data class Tamanho(val larguraDp: Int, val alturaDp: Int)

    fun desenhar(app: Context, gerenciador: AppWidgetManager, tipo: Tipo, ids: IntArray) {
        if (ids.isEmpty()) return
        val membro = Armazem(app).membro
        val retrato = if (membro) Widgets.retrato(app) else null
        val agora = Instant.now()
        val fuso = ZoneId.systemDefault()
        val escala = app.resources.configuration.fontScale

        for (id in ids) {
            val tamanho = tamanho(app, gerenciador, id)
            val visoes = when {
                !membro -> vazio(app, Falta.FORA_DE_GRUPO)
                retrato == null -> vazio(app, Falta.SEM_DADO)
                tipo == Tipo.GRUPO -> grupo(app, retrato, tamanho, escala, agora, fuso)
                else -> {
                    val pessoa = Quadro.escolhida(retrato.pessoas, Widgets.pessoaDo(app, id))
                    when {
                        pessoa == null -> vazio(app, Falta.PESSOA_SAIU)
                        tipo == Tipo.PESSOA -> pessoa(app, pessoa, tamanho, escala, agora, fuso)
                        else -> percursos(app, retrato, pessoa, tamanho, escala, agora, fuso)
                    }
                }
            }
            visoes.setOnClickPendingIntent(android.R.id.background, abrirOApp(app))
            gerenciador.updateAppWidget(id, visoes)
        }
    }

    private fun vazio(app: Context, falta: Falta) = RemoteViews(app.packageName, R.layout.widget_vazio).apply {
        setTextViewText(R.id.titulo, falta.titulo)
        setTextViewText(R.id.detalhe, falta.detalhe)
    }

    private fun pessoa(app: Context, pessoa: Pessoa, tamanho: Tamanho, escala: Float, agora: Instant, fuso: ZoneId): RemoteViews {
        val cartao = Quadro.cartaoDaPessoa(pessoa, agora, fuso)
        return RemoteViews(app.packageName, R.layout.widget_pessoa).apply {
            rosto(app, this, pessoa, ROSTO_DP)
            setTextViewText(R.id.nome, pessoa.nome)
            setTextViewText(R.id.titulo, cartao.titulo)
            setTextViewText(R.id.detalhe, cartao.detalhe)
            texto(this, R.id.bateria, cartao.bateria)
            setViewVisibility(R.id.bateria_icone, if (cartao.bateria == null) View.GONE else View.VISIBLE)
            texto(this, R.id.visto, cartao.visto.takeIf { Quadro.cabeAHoraDaLeitura(tamanho.alturaDp, escala) })
        }
    }

    private fun grupo(app: Context, retrato: Retrato, tamanho: Tamanho, escala: Float, agora: Instant, fuso: ZoneId): RemoteViews {
        val distribuicao = Quadro.distribuir(retrato.pessoas, tamanho.larguraDp, tamanho.alturaDp, escala)
        return RemoteViews(app.packageName, R.layout.widget_grupo).apply {
            listOf(R.id.coluna_1, R.id.coluna_2).forEachIndexed { indice, coluna ->
                val pessoas = distribuicao.colunas.getOrNull(indice).orEmpty()
                // O launcher aplica o desenho novo por cima do anterior: sem limpar, as linhas se somariam.
                removeAllViews(coluna)
                setViewVisibility(coluna, if (pessoas.isEmpty()) View.GONE else View.VISIBLE)
                for (pessoa in pessoas) {
                    addView(
                        coluna,
                        RemoteViews(app.packageName, R.layout.widget_grupo_linha).apply {
                            rosto(app, this, pessoa, ROSTO_DA_LINHA_DP)
                            setTextViewText(R.id.nome, pessoa.nome)
                            setTextViewText(R.id.linha, Quadro.linha(pessoa, agora, fuso))
                        },
                    )
                }
            }
            texto(
                this,
                R.id.mais_gente,
                distribuicao.ocultas.takeIf { it > 0 }?.let { app.getString(R.string.widget_mais_gente, it) },
            )
        }
    }

    private fun percursos(
        app: Context,
        retrato: Retrato,
        pessoa: Pessoa,
        tamanho: Tamanho,
        escala: Float,
        agora: Instant,
        fuso: ZoneId,
    ): RemoteViews {
        val cartao = Quadro.cartaoDePercursos(retrato.percursos, pessoa.id, agora, fuso)
        val comUltimo = cartao.ultimo != null && Quadro.cabeOUltimoPercurso(tamanho.alturaDp, escala)
        return RemoteViews(app.packageName, R.layout.widget_percursos).apply {
            rosto(app, this, pessoa, ROSTO_PEQUENO_DP)
            setTextViewText(R.id.nome, pessoa.nome)
            setTextViewText(R.id.titulo, cartao.titulo)
            setTextViewText(R.id.detalhe, cartao.detalhe)
            texto(this, R.id.ultimo_titulo, cartao.ultimo.takeIf { comUltimo })
            texto(this, R.id.ultimo_detalhe, cartao.detalheDoUltimo.takeIf { comUltimo })
        }
    }

    /** Texto que pode faltar: sem ele a vista some, em vez de ficar ocupando uma linha vazia. */
    private fun texto(visoes: RemoteViews, id: Int, texto: String?) {
        visoes.setViewVisibility(id, if (texto == null) View.GONE else View.VISIBLE)
        visoes.setTextViewText(id, texto.orEmpty())
    }

    /** A foto em círculo; sem foto, a inicial do nome. */
    private fun rosto(app: Context, visoes: RemoteViews, pessoa: Pessoa, ladoDp: Int) {
        val foto = foto(app, pessoa, ladoDp)

        visoes.setTextViewText(R.id.rosto_inicial, Quadro.inicial(pessoa.nome))
        visoes.setViewVisibility(R.id.rosto_inicial, if (foto == null) View.VISIBLE else View.GONE)
        visoes.setViewVisibility(R.id.rosto_foto, if (foto == null) View.GONE else View.VISIBLE)
        foto?.let { visoes.setImageViewBitmap(R.id.rosto_foto, it) }
    }

    /** A foto da pessoa recortada em círculo, se ela tiver uma e o arquivo já estiver no aparelho. */
    fun foto(app: Context, pessoa: Pessoa, ladoDp: Int): Bitmap? =
        Widgets.arquivoDaFoto(app, pessoa)
            ?.takeIf { it.exists() }
            ?.let { emCirculo(it.path, (ladoDp * app.resources.displayMetrics.density).toInt()) }

    private fun emCirculo(caminho: String, lado: Int): Bitmap? {
        val original = BitmapFactory.decodeFile(caminho) ?: return null
        val saida = createBitmap(lado, lado)
        val tela = Canvas(saida)
        val raio = lado / 2f

        val pincel = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG).apply {
            shader = BitmapShader(original, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply {
                setLocalMatrix(Matrix().apply { setScale(lado / original.width.toFloat(), lado / original.height.toFloat()) })
            }
        }
        tela.drawCircle(raio, raio, raio, pincel)

        original.recycle()
        return saida
    }

    /** O launcher dá uma faixa de tamanhos; em pé vale a menor largura com a maior altura. */
    private fun tamanho(app: Context, gerenciador: AppWidgetManager, id: Int): Tamanho {
        val opcoes = gerenciador.getAppWidgetOptions(id)
        val deitado = app.resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE
        val largura = opcoes.getInt(
            if (deitado) AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH else AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH,
        )
        val altura = opcoes.getInt(
            if (deitado) AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT else AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT,
        )
        return Tamanho(largura.takeIf { it > 0 } ?: LADO_PADRAO_DP, altura.takeIf { it > 0 } ?: LADO_PADRAO_DP)
    }

    /** Tocar abre o app, que pede o desbloqueio como em qualquer abertura. */
    private fun abrirOApp(app: Context): PendingIntent = PendingIntent.getActivity(
        app,
        0,
        Intent(app, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
        PendingIntent.FLAG_IMMUTABLE,
    )
}
