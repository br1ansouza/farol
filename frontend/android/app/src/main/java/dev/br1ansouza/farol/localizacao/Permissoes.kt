package dev.br1ansouza.farol.localizacao

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.os.PowerManager
import androidx.core.content.ContextCompat

object Permissoes {
    private fun concedida(context: Context, permissao: String) =
        ContextCompat.checkSelfPermission(context, permissao) == PackageManager.PERMISSION_GRANTED

    fun localizacao(context: Context) = concedida(context, Manifest.permission.ACCESS_FINE_LOCATION)

    fun segundoPlano(context: Context) =
        localizacao(context) && concedida(context, Manifest.permission.ACCESS_BACKGROUND_LOCATION)

    fun atividade(context: Context) = concedida(context, Manifest.permission.ACTIVITY_RECOGNITION)

    /**
     * Sem abrir o app por alguns meses, o Android "hiberna" o aplicativo: tira as
     * permissões e para os trabalhos em segundo plano. Verdadeiro quando o Farol
     * está fora dessa regra. Antes do Android 11 a regra não existe.
     */
    fun livreDePausaPorDesuso(context: Context): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.R || context.packageManager.isAutoRevokeWhitelisted

    fun isentoDeBateria(context: Context): Boolean =
        context.getSystemService(PowerManager::class.java).isIgnoringBatteryOptimizations(context.packageName)
}
