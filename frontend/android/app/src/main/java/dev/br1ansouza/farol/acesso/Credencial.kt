package dev.br1ansouza.farol.acesso

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.PrivateKey
import java.security.Signature
import java.security.spec.ECGenParameterSpec

/**
 * A identidade do aparelho: um par de chaves P-256 no Android Keystore. A
 * chave privada nunca sai de lá; o servidor só conhece a pública.
 *
 * Não exige desbloqueio para assinar: o serviço de localização precisa enviar
 * posições com a tela bloqueada.
 */
object Credencial {
    private const val APELIDO = "farol_aparelho"
    private const val COFRE = "AndroidKeyStore"

    private fun cofre(): KeyStore = KeyStore.getInstance(COFRE).apply { load(null) }

    /** Gera um par novo, descartando o anterior, e devolve a chave pública em base64 (SubjectPublicKeyInfo). */
    fun gerar(): String {
        apagar()
        val gerador = KeyPairGenerator.getInstance(KeyProperties.KEY_ALGORITHM_EC, COFRE)
        gerador.initialize(
            KeyGenParameterSpec.Builder(APELIDO, KeyProperties.PURPOSE_SIGN)
                .setAlgorithmParameterSpec(ECGenParameterSpec("secp256r1"))
                .setDigests(KeyProperties.DIGEST_SHA256)
                .build(),
        )
        return Base64.encodeToString(gerador.generateKeyPair().public.encoded, Base64.NO_WRAP)
    }

    fun assinar(texto: String): String {
        val chave = cofre().getKey(APELIDO, null) as? PrivateKey
            ?: throw IllegalStateException("Aparelho sem credencial.")
        val assinatura = Signature.getInstance("SHA256withECDSA").apply {
            initSign(chave)
            update(texto.toByteArray())
        }
        return Base64.encodeToString(assinatura.sign(), Base64.NO_WRAP)
    }

    fun apagar() {
        cofre().apply { if (containsAlias(APELIDO)) deleteEntry(APELIDO) }
    }
}
