package dev.br1ansouza.farol.mapa

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Shader
import java.io.File

/** Desenha o marcador de um aparelho: círculo com a foto ou, sem foto, a inicial. */
object Marcadores {
    fun desenhar(densidade: Float, inicial: String, foto: File?, selecionado: Boolean, escuro: Boolean): Bitmap {
        val lado = (44 * densidade).toInt()
        val anel = (if (selecionado) 3f else 1.5f) * densidade
        val centro = lado / 2f
        val raio = centro - anel

        val bitmap = Bitmap.createBitmap(lado, lado, Bitmap.Config.ARGB_8888)
        val tela = Canvas(bitmap)
        val pincel = Paint(Paint.ANTI_ALIAS_FLAG)

        val imagem = foto?.takeIf { it.exists() }?.let { BitmapFactory.decodeFile(it.path) }
        if (imagem != null) {
            val escalada = Bitmap.createScaledBitmap(imagem, lado, lado, true)
            pincel.shader = BitmapShader(escalada, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP)
            tela.drawCircle(centro, centro, raio, pincel)
            pincel.shader = null
        } else {
            pincel.color = if (escuro) Color.rgb(20, 20, 20) else Color.rgb(245, 245, 245)
            tela.drawCircle(centro, centro, raio, pincel)
            pincel.color = if (escuro) Color.WHITE else Color.BLACK
            pincel.textAlign = Paint.Align.CENTER
            pincel.textSize = lado * 0.42f
            val base = centro - (pincel.descent() + pincel.ascent()) / 2
            tela.drawText(inicial, centro, base, pincel)
        }

        // Selecionado: anel de destaque. Os demais: fio cinza para separar do mapa.
        pincel.style = Paint.Style.STROKE
        pincel.strokeWidth = anel
        pincel.color = when {
            selecionado && escuro -> Color.WHITE
            selecionado -> Color.BLACK
            else -> Color.rgb(138, 138, 138)
        }
        tela.drawCircle(centro, centro, raio, pincel)
        return bitmap
    }
}
