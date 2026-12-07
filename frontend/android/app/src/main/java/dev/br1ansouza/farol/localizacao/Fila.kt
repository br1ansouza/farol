package dev.br1ansouza.farol.localizacao

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import java.util.UUID
import java.util.concurrent.atomic.AtomicLong

data class PosicaoNaFila(
    val id: String,
    val amostra: Amostra,
    val estado: String,
    val bateria: Int?,
)

/**
 * Fila local das posições que ainda não chegaram ao servidor. Sem rede, o
 * percurso fica aqui e sobe depois.
 */
class Fila private constructor(context: Context) :
    SQLiteOpenHelper(context, "fila_de_posicoes.db", null, 1) {

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(
            """
            CREATE TABLE posicoes (
                id TEXT PRIMARY KEY,
                em_ms INTEGER NOT NULL,
                lat REAL NOT NULL,
                lon REAL NOT NULL,
                precisao_m REAL NOT NULL,
                velocidade_ms REAL,
                rumo_graus REAL,
                estado TEXT NOT NULL,
                bateria INTEGER
            )
            """.trimIndent(),
        )
        db.execSQL("CREATE INDEX posicoes_em_ms ON posicoes (em_ms)")
    }

    override fun onUpgrade(db: SQLiteDatabase, antiga: Int, nova: Int) = Unit

    fun inserir(amostra: Amostra, estado: Estado, bateria: Int?) {
        val valores = ContentValues().apply {
            put("id", UUID.randomUUID().toString())
            put("em_ms", amostra.emMs)
            put("lat", amostra.lat)
            put("lon", amostra.lon)
            put("precisao_m", amostra.precisaoM)
            amostra.velocidadeMs?.let { put("velocidade_ms", it) }
            amostra.rumoGraus?.let { put("rumo_graus", it) }
            put("estado", estado.nome)
            bateria?.let { put("bateria", it) }
        }
        writableDatabase.insert("posicoes", null, valores)
        // Contar a fila a cada posição seria trabalho à toa; de tempos em tempos basta.
        if (insercoes.incrementAndGet() % INTERVALO_DA_CONFERENCIA == 0L) apararSeCheia()
    }

    fun proximas(limite: Int): List<PosicaoNaFila> = ler("em_ms ASC", limite)

    fun ultimas(limite: Int): List<PosicaoNaFila> = ler("em_ms DESC", limite)

    fun remover(ids: List<String>) {
        if (ids.isEmpty()) return
        val marcadores = ids.joinToString(",") { "?" }
        writableDatabase.delete("posicoes", "id IN ($marcadores)", ids.toTypedArray())
    }

    fun tamanho(): Long =
        readableDatabase.compileStatement("SELECT COUNT(*) FROM posicoes").use { it.simpleQueryForLong() }

    fun limpar() {
        writableDatabase.delete("posicoes", null, null)
    }

    // Muito tempo sem rede não pode encher o armazenamento: descarta as mais antigas.
    private fun apararSeCheia() {
        if (tamanho() <= LIMITE) return
        writableDatabase.execSQL(
            "DELETE FROM posicoes WHERE id IN (SELECT id FROM posicoes ORDER BY em_ms ASC LIMIT ?)",
            arrayOf(LIMITE / 10),
        )
    }

    private fun ler(ordem: String, limite: Int): List<PosicaoNaFila> =
        readableDatabase.query("posicoes", null, null, null, null, null, ordem, limite.toString()).use { c ->
            buildList {
                while (c.moveToNext()) {
                    add(
                        PosicaoNaFila(
                            id = c.getString(c.getColumnIndexOrThrow("id")),
                            amostra = Amostra(
                                lat = c.getDouble(c.getColumnIndexOrThrow("lat")),
                                lon = c.getDouble(c.getColumnIndexOrThrow("lon")),
                                precisaoM = c.getFloat(c.getColumnIndexOrThrow("precisao_m")),
                                velocidadeMs = c.getColumnIndexOrThrow("velocidade_ms")
                                    .let { if (c.isNull(it)) null else c.getFloat(it) },
                                rumoGraus = c.getColumnIndexOrThrow("rumo_graus")
                                    .let { if (c.isNull(it)) null else c.getFloat(it) },
                                emMs = c.getLong(c.getColumnIndexOrThrow("em_ms")),
                            ),
                            estado = c.getString(c.getColumnIndexOrThrow("estado")),
                            bateria = c.getColumnIndexOrThrow("bateria")
                                .let { if (c.isNull(it)) null else c.getInt(it) },
                        ),
                    )
                }
            }
        }

    companion object {
        private const val LIMITE = 20_000L
        private const val INTERVALO_DA_CONFERENCIA = 200L
        private val insercoes = AtomicLong()

        @Volatile
        private var instancia: Fila? = null

        fun de(context: Context): Fila =
            instancia ?: synchronized(this) {
                instancia ?: Fila(context.applicationContext).also { instancia = it }
            }
    }
}
