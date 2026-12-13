package dev.br1ansouza.farol.localizacao

import android.content.Context
import android.content.SharedPreferences
import org.json.JSONObject

enum class Contador(val chave: String) {
    GPS_LIGADO("gps_ligado"),
    CERCAS_ARMADAS("cercas_armadas"),
    POSICOES_GRAVADAS("posicoes_gravadas"),
    POSICOES_ENVIADAS("posicoes_enviadas"),
    FALHAS_DE_ENVIO("falhas_de_envio"),
    FALHAS_AO_ARMAR("falhas_ao_armar"),

    // O que mantém a coleta de pé: as conferências periódicas e as vezes em que o
    // Android recusou o serviço de percurso.
    CONFERENCIAS("conferencias"),
    SERVICO_RECUSADO("servico_recusado"),

    // Caminho do recado: o aviso chegou, o recado foi buscado, a notificação foi mostrada.
    AVISOS_DE_RECADO("avisos_de_recado"),
    RECADOS_BUSCADOS("recados_buscados"),
    RECADOS_NOTIFICADOS("recados_notificados"),
}

/** Estado que precisa sobreviver ao processo ser morto e ao aparelho reiniciar. */
class Armazem(context: Context) {
    private val prefs: SharedPreferences =
        context.applicationContext.getSharedPreferences("farol_localizacao", Context.MODE_PRIVATE)

    var ativo: Boolean
        get() = prefs.getBoolean("ativo", false)
        set(valor) = prefs.edit().putBoolean("ativo", valor).apply()

    var situacao: Situacao
        get() = prefs.getString("situacao", null)?.let(::lerSituacao) ?: Situacao()
        set(valor) = prefs.edit().putString("situacao", escreverSituacao(valor)).apply()

    var urlDoServidor: String?
        get() = prefs.getString("url_do_servidor", null)
        set(valor) = prefs.edit().putString("url_do_servidor", valor).apply()

    /** Identificador que o servidor deu a este aparelho ao entrar no grupo. */
    var idDoAparelho: String?
        get() = prefs.getString("id_do_aparelho", null)
        set(valor) = prefs.edit().putString("id_do_aparelho", valor).apply()

    val membro: Boolean
        get() = urlDoServidor != null && idDoAparelho != null

    /** Saiu ou foi removido do grupo: nada do que identificava o aparelho fica para trás. */
    fun esquecerGrupo() {
        prefs.edit().remove("url_do_servidor").remove("id_do_aparelho").remove("situacao").putBoolean("ativo", false).apply()
    }

    fun contar(contador: Contador, quanto: Int = 1) {
        val chave = "contador_${contador.chave}"
        prefs.edit().putLong(chave, prefs.getLong(chave, 0) + quanto).apply()
    }

    fun contadores(): Map<String, Long> =
        Contador.entries.associate { it.chave to prefs.getLong("contador_${it.chave}", 0) }

    private fun escreverSituacao(s: Situacao): String = JSONObject().apply {
        put("estado", s.estado.name)
        put("economia", s.economia)
        put("rapidas", s.rapidasSeguidas)
        s.cerca?.let { put("cerca", JSONObject().put("lat", it.lat).put("lon", it.lon).put("raio", it.raioM.toDouble())) }
        s.ultima?.let { put("ultima", escreverAmostra(it)) }
        s.ancoraParada?.let { put("ancora", escreverAmostra(it)) }
        s.desde?.let { put("desde", it) }
        s.sondagemDesde?.let { put("sondagem", it) }
        s.leituraAvulsaEm?.let { put("leitura_avulsa", it) }
    }.toString()

    private fun lerSituacao(texto: String): Situacao {
        val json = JSONObject(texto)
        return Situacao(
            estado = Estado.valueOf(json.getString("estado")),
            economia = json.optBoolean("economia"),
            rapidasSeguidas = json.optInt("rapidas"),
            cerca = json.optJSONObject("cerca")?.let {
                Cerca(it.getDouble("lat"), it.getDouble("lon"), it.getDouble("raio").toFloat())
            },
            ultima = json.optJSONObject("ultima")?.let(::lerAmostra),
            ancoraParada = json.optJSONObject("ancora")?.let(::lerAmostra),
            desde = json.instante("desde"),
            sondagemDesde = json.instante("sondagem"),
            leituraAvulsaEm = json.instante("leitura_avulsa"),
        )
    }

    // Ausente no que foi salvo por uma versão anterior do app.
    private fun JSONObject.instante(chave: String): Long? = if (has(chave)) getLong(chave) else null

    private fun escreverAmostra(a: Amostra): JSONObject = JSONObject().apply {
        put("lat", a.lat)
        put("lon", a.lon)
        put("precisao", a.precisaoM.toDouble())
        a.velocidadeMs?.let { put("velocidade", it.toDouble()) }
        a.rumoGraus?.let { put("rumo", it.toDouble()) }
        put("em", a.emMs)
    }

    private fun lerAmostra(json: JSONObject) = Amostra(
        lat = json.getDouble("lat"),
        lon = json.getDouble("lon"),
        precisaoM = json.getDouble("precisao").toFloat(),
        velocidadeMs = if (json.has("velocidade")) json.getDouble("velocidade").toFloat() else null,
        rumoGraus = if (json.has("rumo")) json.getDouble("rumo").toFloat() else null,
        emMs = json.getLong("em"),
    )
}
