package dev.br1ansouza.farol.localizacao

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.os.PowerManager
import androidx.core.content.ContextCompat

object Permissoes {
    private fun concedida(context: Context, permissao: String) =
        ContextCompat.checkSelfPermission(context, permissao) == PackageManager.PERMISSION_GRANTED

    fun localizacao(context: Context) = concedida(context, Manifest.permission.ACCESS_FINE_LOCATION)

    fun segundoPlano(context: Context) =
        localizacao(context) && concedida(context, Manifest.permission.ACCESS_BACKGROUND_LOCATION)

    fun atividade(context: Context) = concedida(context, Manifest.permission.ACTIVITY_RECOGNITION)

    fun isentoDeBateria(context: Context): Boolean =
        context.getSystemService(PowerManager::class.java).isIgnoringBatteryOptimizations(context.packageName)
}
