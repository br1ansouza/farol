package dev.br1ansouza.farol.widget

import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import java.time.Instant
import java.time.format.DateTimeParseException

/**
 * Lê o que o servidor responde e o que fica guardado no aparelho para os
 * widgets. O que fica guardado tem o mesmo formato da resposta, sem os campos
 * que o widget não usa: a coordenada não é gravada.
 */
object Retratos {
    /** Das respostas de `/api/grupo` e `/api/percursos`. Nulo se alguma veio fora do formato. */
    fun doServidor(grupo: String, percursos: String, buscadoEm: Instant): Retrato? = lendo {
        Retrato(
            buscadoEm,
            pessoas(JSONObject(grupo).getJSONArray("aparelhos")),
            percursos(JSONObject(percursos).getJSONArray("percursos")),
        )
    }

    /** O retrato guardado, se for do aparelho que está no grupo agora. */
    fun ler(texto: String, aparelhoId: String): Retrato? = lendo {
        val json = JSONObject(texto)
        if (json.getString("aparelho_id") != aparelhoId) return@lendo null
        Retrato(
            Instant.parse(json.getString("buscado_em")),
            pessoas(json.getJSONArray("aparelhos")),
            percursos(json.getJSONArray("percursos")),
        )
    }

    fun escrever(retrato: Retrato, aparelhoId: String): String = JSONObject().apply {
        put("aparelho_id", aparelhoId)
        put("buscado_em", retrato.buscadoEm.toString())
        put("aparelhos", JSONArray(retrato.pessoas.map(::pessoa)))
        put("percursos", JSONArray(retrato.percursos.map(::percurso)))
    }.toString()

    private fun <T> lendo(bloco: () -> T?): T? = try {
        bloco()
    } catch (_: JSONException) {
        null
    } catch (_: DateTimeParseException) {
        null
    } catch (_: IllegalArgumentException) {
        // Estado de movimento que esta versão do app não conhece.
        null
    }

    private fun pessoas(lista: JSONArray): List<Pessoa> = List(lista.length()) { indice ->
        val json = lista.getJSONObject(indice)
        Pessoa(
            id = json.getString("id"),
            nome = json.getString("nome"),
            fotoHash = json.texto("foto_hash"),
            pausado = json.optBoolean("pausado", false),
            este = json.optBoolean("este", false),
            leitura = json.optJSONObject("estado")?.let(::leitura),
        )
    }

    private fun leitura(json: JSONObject): Leitura {
        val vistoEm = Instant.parse(json.getString("visto_em"))
        return Leitura(
            movimento = Movimento.valueOf(json.getString("estado").uppercase()),
            velocidadeMs = if (json.isNull("velocidade_ms")) null else json.getDouble("velocidade_ms"),
            bateria = if (json.isNull("bateria")) null else json.getInt("bateria"),
            vistoEm = vistoEm,
            desde = json.texto("desde")?.let(Instant::parse) ?: vistoEm,
            lugar = json.texto("lugar"),
        )
    }

    private fun percursos(lista: JSONArray): List<Percurso> = List(lista.length()) { indice ->
        val json = lista.getJSONObject(indice)
        Percurso(
            aparelhoId = json.getString("aparelho_id"),
            inicioEm = Instant.parse(json.getString("inicio_em")),
            origem = json.texto("origem"),
            destino = json.texto("destino"),
            duracaoS = json.getLong("duracao_s"),
            distanciaM = json.getDouble("distancia_m"),
        )
    }

    private fun pessoa(pessoa: Pessoa): JSONObject = JSONObject().apply {
        put("id", pessoa.id)
        put("nome", pessoa.nome)
        put("foto_hash", pessoa.fotoHash ?: JSONObject.NULL)
        put("pausado", pessoa.pausado)
        put("este", pessoa.este)
        put(
            "estado",
            pessoa.leitura?.let {
                JSONObject().apply {
                    put("estado", it.movimento.name.lowercase())
                    put("velocidade_ms", it.velocidadeMs ?: JSONObject.NULL)
                    put("bateria", it.bateria ?: JSONObject.NULL)
                    put("visto_em", it.vistoEm.toString())
                    put("desde", it.desde.toString())
                    put("lugar", it.lugar ?: JSONObject.NULL)
                }
            } ?: JSONObject.NULL,
        )
    }

    private fun percurso(percurso: Percurso): JSONObject = JSONObject().apply {
        put("aparelho_id", percurso.aparelhoId)
        put("inicio_em", percurso.inicioEm.toString())
        put("origem", percurso.origem ?: JSONObject.NULL)
        put("destino", percurso.destino ?: JSONObject.NULL)
        put("duracao_s", percurso.duracaoS)
        put("distancia_m", percurso.distanciaM)
    }

    // `optString` devolveria o texto "null" para um campo nulo.
    private fun JSONObject.texto(chave: String): String? = if (isNull(chave)) null else getString(chave)
}
