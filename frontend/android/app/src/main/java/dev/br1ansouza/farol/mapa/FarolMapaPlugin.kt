package dev.br1ansouza.farol.mapa

import android.annotation.SuppressLint
import android.graphics.Color
import android.graphics.PointF
import android.graphics.RectF
import android.view.MotionEvent
import android.view.ViewGroup
import com.getcapacitor.JSObject
import com.getcapacitor.Plugin
import com.getcapacitor.PluginCall
import com.getcapacitor.PluginMethod
import com.getcapacitor.annotation.CapacitorPlugin
import org.maplibre.android.MapLibre
import org.maplibre.android.camera.CameraUpdateFactory
import org.maplibre.android.geometry.LatLng
import org.maplibre.android.geometry.LatLngBounds
import org.maplibre.android.maps.MapLibreMap
import org.maplibre.android.maps.MapView
import org.maplibre.android.maps.Style
import org.maplibre.android.style.expressions.Expression
import org.maplibre.android.style.layers.FillLayer
import org.maplibre.android.style.layers.LineLayer
import org.maplibre.android.style.layers.PropertyFactory
import org.maplibre.android.style.layers.SymbolLayer
import org.maplibre.android.style.sources.GeoJsonSource
import org.maplibre.geojson.Feature
import org.maplibre.geojson.FeatureCollection
import org.maplibre.geojson.LineString
import org.maplibre.geojson.Point
import org.maplibre.geojson.Polygon
import java.io.File
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

private data class AparelhoNoMapa(
    val id: String,
    val lat: Double,
    val lon: Double,
    val inicial: String,
    val foto: String?,
    val selecionado: Boolean,
)

/**
 * Mapa nativo desenhado atrás da WebView. A interface fica transparente na
 * região do mapa e os toques dessa região são entregues a ele.
 */
@CapacitorPlugin(name = "FarolMapa")
class FarolMapaPlugin : Plugin() {
    private var vista: MapView? = null
    private var mapa: MapLibreMap? = null
    private var estilo: Style? = null
    private var escuro = true
    private var visivel = false
    private var regiao = RectF()
    private var toqueNoMapa = false
    private var aparelhos: List<AparelhoNoMapa> = emptyList()
    private var enquadrado = false
    private var lugares: List<Feature> = emptyList()
    private var tracado: List<Point> = emptyList()

    @SuppressLint("ClickableViewAccessibility")
    override fun load() {
        // Quem começou o toque na região do mapa continua falando com o mapa até soltar.
        bridge.webView.setOnTouchListener { _, evento ->
            if (evento.actionMasked == MotionEvent.ACTION_DOWN) {
                toqueNoMapa = visivel && regiao.contains(evento.x, evento.y)
            }
            if (toqueNoMapa) vista?.dispatchTouchEvent(evento)
            toqueNoMapa
        }
    }

    @PluginMethod
    fun mostrar(call: PluginCall) {
        val densidade = context.resources.displayMetrics.density
        val pedido = call.getObject("regiao")
        val novaRegiao = RectF(
            pedido.optDouble("x", 0.0).toFloat() * densidade,
            pedido.optDouble("y", 0.0).toFloat() * densidade,
            (pedido.optDouble("x", 0.0) + pedido.optDouble("largura", 0.0)).toFloat() * densidade,
            (pedido.optDouble("y", 0.0) + pedido.optDouble("altura", 0.0)).toFloat() * densidade,
        )
        val temaEscuro = call.getBoolean("escuro", true) ?: true

        activity.runOnUiThread {
            regiao = novaRegiao
            visivel = true
            bridge.webView.setBackgroundColor(Color.TRANSPARENT)

            val existente = vista
            if (existente == null) {
                criar(temaEscuro)
            } else {
                existente.visibility = android.view.View.VISIBLE
                existente.onStart()
                existente.onResume()
                if (temaEscuro != escuro) aplicarEstilo(temaEscuro)
            }
            ajustarMargens()
            call.resolve()
        }
    }

    /** Fora da tela do mapa nada é renderizado. */
    @PluginMethod
    fun esconder(call: PluginCall) {
        activity.runOnUiThread {
            visivel = false
            vista?.let {
                it.onPause()
                it.onStop()
                it.visibility = android.view.View.GONE
            }
            call.resolve()
        }
    }

    @PluginMethod
    fun definirAparelhos(call: PluginCall) {
        val lista = call.getArray("aparelhos")
        val novos = (0 until lista.length()).map { indice ->
            val item = lista.getJSONObject(indice)
            AparelhoNoMapa(
                id = item.getString("id"),
                lat = item.getDouble("lat"),
                lon = item.getDouble("lon"),
                inicial = item.optString("inicial", "?"),
                foto = item.optString("foto").ifEmpty { null },
                selecionado = item.optBoolean("selecionado", false),
            )
        }
        activity.runOnUiThread {
            aparelhos = novos
            desenharAparelhos()
            call.resolve()
        }
    }

    /** Lugares do grupo: o contorno fino do raio de cada um. */
    @PluginMethod
    fun definirLugares(call: PluginCall) {
        val lista = call.getArray("lugares")
        val novos = (0 until lista.length()).map { indice ->
            val item = lista.getJSONObject(indice)
            circulo(item.getDouble("lat"), item.getDouble("lon"), item.getDouble("raioM"))
        }
        activity.runOnUiThread {
            lugares = novos
            desenharLugares()
            call.resolve()
        }
    }

    /** Traçado de um percurso: linha fina sobre o mapa. Lista vazia apaga. */
    @PluginMethod
    fun definirTracado(call: PluginCall) {
        val lista = call.getArray("pontos")
        val pontos = (0 until lista.length()).map { indice ->
            val par = lista.getJSONArray(indice)
            Point.fromLngLat(par.getDouble(0), par.getDouble(1))
        }
        activity.runOnUiThread {
            tracado = pontos
            desenharTracado()
            if (pontos.size >= 2) {
                val limites = LatLngBounds.Builder()
                    .apply { pontos.forEach { include(LatLng(it.latitude(), it.longitude())) } }
                    .build()
                mapa?.animateCamera(enquadrando(limites, 40), 200)
            }
            call.resolve()
        }
    }

    /** Onde o centro da área visível do mapa está apontando. */
    @PluginMethod
    fun centro(call: PluginCall) {
        activity.runOnUiThread {
            val alvo = mapa?.cameraPosition?.target
            if (alvo == null) {
                call.reject("O mapa ainda não carregou.")
            } else {
                call.resolve(JSObject().put("lat", alvo.latitude).put("lon", alvo.longitude))
            }
        }
    }

    @PluginMethod
    fun focar(call: PluginCall) {
        val lat = call.getDouble("lat")
        val lon = call.getDouble("lon")
        if (lat == null || lon == null) {
            call.reject("Posição inválida.")
            return
        }
        activity.runOnUiThread {
            mapa?.animateCamera(CameraUpdateFactory.newLatLngZoom(LatLng(lat, lon), 15.0), 200)
            call.resolve()
        }
    }

    override fun handleOnStart() {
        if (visivel) vista?.onStart()
    }

    override fun handleOnResume() {
        if (visivel) vista?.onResume()
    }

    override fun handleOnPause() {
        if (visivel) vista?.onPause()
    }

    override fun handleOnStop() {
        if (visivel) vista?.onStop()
    }

    override fun handleOnDestroy() {
        vista?.onDestroy()
        vista = null
        mapa = null
        estilo = null
    }

    private fun criar(temaEscuro: Boolean) {
        MapLibre.getInstance(context)
        val nova = MapView(context)
        nova.onCreate(null)
        // Índice 0: fica atrás da WebView.
        (bridge.webView.parent as ViewGroup).addView(
            nova,
            0,
            ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT),
        )
        nova.onStart()
        nova.onResume()
        vista = nova

        nova.getMapAsync { pronto ->
            mapa = pronto
            // Mapa simples: sem girar e sem inclinar.
            pronto.uiSettings.isRotateGesturesEnabled = false
            pronto.uiSettings.isTiltGesturesEnabled = false
            pronto.uiSettings.isCompassEnabled = false
            pronto.uiSettings.isLogoEnabled = false
            pronto.uiSettings.setAttributionTintColor(Color.rgb(138, 138, 138))
            pronto.addOnMapClickListener { ponto ->
                val tela: PointF = pronto.projection.toScreenLocation(ponto)
                val tocado = pronto.queryRenderedFeatures(tela, CAMADA).firstOrNull()?.getStringProperty("id")
                if (tocado != null) notifyListeners("aparelhoTocado", JSObject().put("id", tocado))
                tocado != null
            }
            ajustarMargens()
            aplicarEstilo(temaEscuro)
        }
    }

    private fun aplicarEstilo(temaEscuro: Boolean) {
        escuro = temaEscuro
        estilo = null
        val endereco = if (temaEscuro) ESTILO_ESCURO else ESTILO_CLARO
        mapa?.setStyle(Style.Builder().fromUri(endereco)) { carregado ->
            // Lugares por baixo dos marcadores: contorno fino, preenchimento quase invisível.
            carregado.addSource(GeoJsonSource(FONTE_DE_LUGARES))
            carregado.addLayer(
                FillLayer("lugares-area", FONTE_DE_LUGARES).withProperties(
                    PropertyFactory.fillColor(COR_DO_LUGAR),
                    PropertyFactory.fillOpacity(0.07f),
                ),
            )
            carregado.addLayer(
                LineLayer("lugares-contorno", FONTE_DE_LUGARES).withProperties(
                    PropertyFactory.lineColor(COR_DO_LUGAR),
                    PropertyFactory.lineWidth(1.5f),
                ),
            )
            carregado.addSource(GeoJsonSource(FONTE_DO_TRACADO))
            carregado.addLayer(
                LineLayer("tracado", FONTE_DO_TRACADO).withProperties(
                    PropertyFactory.lineColor(if (temaEscuro) Color.WHITE else Color.BLACK),
                    PropertyFactory.lineWidth(2.5f),
                    PropertyFactory.lineCap("round"),
                    PropertyFactory.lineJoin("round"),
                ),
            )
            carregado.addSource(GeoJsonSource(FONTE))
            carregado.addLayer(
                SymbolLayer(CAMADA, FONTE).withProperties(
                    PropertyFactory.iconImage(Expression.get("icone")),
                    PropertyFactory.iconAllowOverlap(true),
                    PropertyFactory.iconIgnorePlacement(true),
                    PropertyFactory.symbolSortKey(Expression.get("ordem")),
                ),
            )
            estilo = carregado
            desenharLugares()
            desenharTracado()
            desenharAparelhos()
        }
    }

    private fun desenharAparelhos() {
        val pronto = estilo ?: return
        val densidade = context.resources.displayMetrics.density

        val pontos = aparelhos.map { aparelho ->
            // O nome da imagem muda quando a foto ou a seleção mudam; o resto é reaproveitado.
            val icone = "aparelho-${aparelho.id}-${aparelho.foto.hashCode()}-${aparelho.selecionado}"
            if (pronto.getImage(icone) == null) {
                val foto = aparelho.foto?.let(::File)
                pronto.addImage(icone, Marcadores.desenhar(densidade, aparelho.inicial, foto, aparelho.selecionado, escuro))
            }
            Feature.fromGeometry(Point.fromLngLat(aparelho.lon, aparelho.lat)).apply {
                addStringProperty("id", aparelho.id)
                addStringProperty("icone", icone)
                addNumberProperty("ordem", if (aparelho.selecionado) 1 else 0)
            }
        }
        pronto.getSourceAs<GeoJsonSource>(FONTE)?.setGeoJson(FeatureCollection.fromFeatures(pontos))

        // Só na primeira vez: depois disso a câmera é de quem está olhando.
        if (!enquadrado && aparelhos.isNotEmpty()) {
            enquadrado = true
            enquadrar()
        }
    }

    private fun desenharTracado() {
        val linha = if (tracado.size >= 2) listOf(Feature.fromGeometry(LineString.fromLngLats(tracado))) else emptyList()
        estilo?.getSourceAs<GeoJsonSource>(FONTE_DO_TRACADO)?.setGeoJson(FeatureCollection.fromFeatures(linha))
    }

    private fun desenharLugares() {
        estilo?.getSourceAs<GeoJsonSource>(FONTE_DE_LUGARES)?.setGeoJson(FeatureCollection.fromFeatures(lugares))
    }

    /** Aproxima o círculo do raio por um polígono; na escala de um bairro a diferença não aparece. */
    private fun circulo(lat: Double, lon: Double, raioM: Double): Feature {
        val grausDeLat = raioM / 111_320.0
        val grausDeLon = grausDeLat / cos(Math.toRadians(lat)).coerceAtLeast(0.01)
        val pontos = (0..LADOS_DO_CIRCULO).map { indice ->
            val angulo = 2 * PI * indice / LADOS_DO_CIRCULO
            Point.fromLngLat(lon + grausDeLon * cos(angulo), lat + grausDeLat * sin(angulo))
        }
        return Feature.fromGeometry(Polygon.fromLngLats(listOf(pontos)))
    }

    private fun enquadrar() {
        val pronto = mapa ?: return
        if (aparelhos.size == 1) {
            val unico = aparelhos.first()
            pronto.moveCamera(CameraUpdateFactory.newLatLngZoom(LatLng(unico.lat, unico.lon), 14.0))
            return
        }
        val limites = LatLngBounds.Builder().apply { aparelhos.forEach { include(LatLng(it.lat, it.lon)) } }.build()
        pronto.moveCamera(enquadrando(limites, 56))
    }

    /** Enquadra os limites dentro da região visível do mapa, não da tela inteira. */
    private fun enquadrando(limites: LatLngBounds, folgaDp: Int): org.maplibre.android.camera.CameraUpdate {
        val folga = (folgaDp * context.resources.displayMetrics.density).toInt()
        val largura = bridge.webView.width
        val altura = bridge.webView.height
        return CameraUpdateFactory.newLatLngBounds(
            limites,
            regiao.left.toInt() + folga,
            regiao.top.toInt() + folga,
            (largura - regiao.right).toInt().coerceAtLeast(0) + folga,
            (altura - regiao.bottom).toInt().coerceAtLeast(0) + folga,
        )
    }

    /** O centro útil do mapa é o centro da região visível, não o da tela inteira. */
    private fun ajustarMargens() {
        val pronto = mapa ?: return
        val altura = bridge.webView.height
        val largura = bridge.webView.width
        if (altura == 0 || regiao.isEmpty) return
        val esquerda = regiao.left.toInt()
        val topo = regiao.top.toInt()
        val direita = (largura - regiao.right).toInt().coerceAtLeast(0)
        val base = (altura - regiao.bottom).toInt().coerceAtLeast(0)
        pronto.setPadding(esquerda, topo, direita, base)
        val margem = (8 * context.resources.displayMetrics.density).toInt()
        pronto.uiSettings.setAttributionMargins(esquerda + margem, 0, 0, base + margem)
    }

    companion object {
        private const val FONTE = "aparelhos"
        private const val CAMADA = "aparelhos"
        private const val FONTE_DE_LUGARES = "lugares"
        private const val FONTE_DO_TRACADO = "tracado"
        private const val LADOS_DO_CIRCULO = 64
        private val COR_DO_LUGAR = Color.rgb(138, 138, 138)

        // Estilos abertos em tons de cinza, sem chave. Trocar por tiles próprios é decisão de deploy.
        private const val ESTILO_ESCURO = "https://tiles.openfreemap.org/styles/dark"
        private const val ESTILO_CLARO = "https://tiles.openfreemap.org/styles/positron"
    }
}
