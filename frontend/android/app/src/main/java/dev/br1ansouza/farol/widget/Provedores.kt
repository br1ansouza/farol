package dev.br1ansouza.farol.widget

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.os.Bundle

/**
 * O que os três widgets têm em comum com o Android: ele avisa quando um é posto
 * na tela, muda de tamanho ou sai, e de hora em hora pede um desenho novo.
 */
abstract class WidgetDoFarol(private val tipo: Tipo) : AppWidgetProvider() {
    override fun onEnabled(context: Context) {
        Widgets.buscarOPrimeiroRetrato(context)
    }

    override fun onUpdate(context: Context, gerenciador: AppWidgetManager, ids: IntArray) {
        Desenho.desenhar(context.applicationContext, gerenciador, tipo, ids)
    }

    // Outro tamanho muda quanta gente e quanto texto cabem.
    override fun onAppWidgetOptionsChanged(context: Context, gerenciador: AppWidgetManager, id: Int, opcoes: Bundle) {
        Desenho.desenhar(context.applicationContext, gerenciador, tipo, intArrayOf(id))
    }

    override fun onDeleted(context: Context, ids: IntArray) {
        Widgets.aoRemover(context, ids)
    }
}

/** Uma pessoa do grupo: o que está fazendo, desde quando, bateria e a hora da última notícia. */
class WidgetDaPessoa : WidgetDoFarol(Tipo.PESSOA)

/** Um rosto por aparelho, com a situação de cada um em uma linha. */
class WidgetDoGrupo : WidgetDoFarol(Tipo.GRUPO)

/** Quanto uma pessoa rodou hoje e o último percurso dela. */
class WidgetDePercursos : WidgetDoFarol(Tipo.PERCURSOS)
