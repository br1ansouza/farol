package dev.br1ansouza.farol.widget

import com.getcapacitor.Plugin
import com.getcapacitor.annotation.CapacitorPlugin

/**
 * Não tem método para a interface: existe para saber quando o app sai da tela.
 * É a hora em que os widgets voltam a ser vistos, e o servidor acabou de ser usado.
 */
@CapacitorPlugin(name = "FarolWidget")
class FarolWidgetPlugin : Plugin() {
    override fun handleOnPause() {
        Widgets.aoSairDoApp(context)
        super.handleOnPause()
    }
}
