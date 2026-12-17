package dev.br1ansouza.farol.widget

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.os.Bundle
import android.view.View
import android.view.ViewGroup
import android.widget.ArrayAdapter
import android.widget.ImageView
import android.widget.ListView
import android.widget.TextView
import dev.br1ansouza.farol.R
import dev.br1ansouza.farol.localizacao.Armazem
import java.time.Instant
import java.time.ZoneId
import kotlin.concurrent.thread

/**
 * A tela que o launcher abre para dizer de quem é o widget de pessoa ou de
 * percursos. Mostra o mesmo que o widget do grupo mostraria, e nada além.
 */
class EscolhaDaPessoa : Activity() {
    private var widgetId = AppWidgetManager.INVALID_APPWIDGET_ID

    override fun onCreate(estadoSalvo: Bundle?) {
        super.onCreate(estadoSalvo)
        // Sair sem escolher desiste do widget.
        setResult(RESULT_CANCELED)
        widgetId = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
        if (widgetId == AppWidgetManager.INVALID_APPWIDGET_ID) {
            finish()
            return
        }
        setContentView(R.layout.widget_escolha)

        val retrato = Widgets.retrato(this)
        when {
            !Armazem(this).membro -> avisar(Falta.FORA_DE_GRUPO.detalhe)
            retrato != null -> listar(retrato)
            else -> {
                avisar(getString(R.string.widget_escolha_carregando))
                thread(name = "farol-widgets-escolha") {
                    Widgets.renovar(applicationContext, intervaloMs = 0)
                    val buscado = Widgets.retrato(applicationContext)
                    runOnUiThread {
                        if (isDestroyed) return@runOnUiThread
                        if (buscado != null) listar(buscado) else avisar(Falta.SEM_DADO.detalhe)
                    }
                }
            }
        }
    }

    private fun avisar(texto: String) {
        findViewById<TextView>(R.id.aviso).apply {
            text = texto
            visibility = View.VISIBLE
        }
    }

    private fun listar(retrato: Retrato) {
        findViewById<TextView>(R.id.aviso).visibility = View.GONE
        val pessoas = Quadro.emOrdem(retrato.pessoas)
        val agora = Instant.now()
        val fuso = ZoneId.systemDefault()

        findViewById<ListView>(R.id.pessoas).apply {
            adapter = object : ArrayAdapter<Pessoa>(this@EscolhaDaPessoa, R.layout.widget_grupo_linha, R.id.nome, pessoas) {
                override fun getView(posicao: Int, reaproveitada: View?, pai: ViewGroup): View {
                    val linha = reaproveitada ?: layoutInflater.inflate(R.layout.widget_grupo_linha, pai, false)
                    val pessoa = pessoas[posicao]
                    val foto = Desenho.foto(applicationContext, pessoa, Desenho.ROSTO_DA_LINHA_DP)

                    linha.minimumHeight = (ALTURA_DE_TOQUE_DP * resources.displayMetrics.density).toInt()
                    linha.findViewById<TextView>(R.id.nome).text = pessoa.nome
                    linha.findViewById<TextView>(R.id.linha).text = Quadro.linha(pessoa, agora, fuso)
                    linha.findViewById<TextView>(R.id.rosto_inicial).apply {
                        text = Quadro.inicial(pessoa.nome)
                        visibility = if (foto == null) View.VISIBLE else View.GONE
                    }
                    linha.findViewById<ImageView>(R.id.rosto_foto).apply {
                        setImageBitmap(foto)
                        visibility = if (foto == null) View.GONE else View.VISIBLE
                    }
                    return linha
                }
            }
            setOnItemClickListener { _, _, posicao, _ -> escolher(pessoas[posicao]) }
        }
    }

    private fun escolher(pessoa: Pessoa) {
        Widgets.escolherPessoa(this, widgetId, pessoa.id)
        Widgets.redesenhar(this)
        setResult(RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId))
        finish()
    }

    private companion object {
        const val ALTURA_DE_TOQUE_DP = 48
    }
}
