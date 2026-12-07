import type { GeoJSONSource, LngLatBoundsLike, Map as MapaGl } from 'maplibre-gl';

/**
 * Controle do mapa para o resto do app. O mapa é MapLibre GL JS, todo em
 * TypeScript; as telas falam com ele por aqui sem conhecer a biblioteca.
 */

export interface Ponto {
  lat: number;
  lon: number;
}

export interface LugarNoMapa extends Ponto {
  raioM: number;
}

export const FONTE_DE_LUGARES = 'lugares';
export const FONTE_DO_TRACADO = 'tracado';

const LADOS_DO_CIRCULO = 64;
const ZOOM_PADRAO = 15;
const DURACAO_MS = 250;

let instancia: MapaGl | null = null;
let aparelhos: Ponto[] = [];
let lugares: LugarNoMapa[] = [];
let tracado: [number, number][] = [];
let margemInferior = 0;
// Para onde a câmera está indo. Mudar a margem no meio do caminho não pode cancelar a viagem.
let destino: { center: [number, number]; zoom: number } | null = null;

/** Aproxima o círculo do raio por um polígono; na escala de um bairro a diferença não aparece. */
function circulo({ lat, lon, raioM }: LugarNoMapa) {
  const grausDeLat = raioM / 111_320;
  const grausDeLon = grausDeLat / Math.max(Math.cos((lat * Math.PI) / 180), 0.01);
  const pontos = Array.from({ length: LADOS_DO_CIRCULO + 1 }, (_, indice) => {
    const angulo = (2 * Math.PI * indice) / LADOS_DO_CIRCULO;
    return [lon + grausDeLon * Math.cos(angulo), lat + grausDeLat * Math.sin(angulo)];
  });
  return {
    type: 'Feature' as const,
    properties: {},
    geometry: { type: 'Polygon' as const, coordinates: [pontos] },
  };
}

function limitesDe(pontos: [number, number][]): LngLatBoundsLike {
  const lons = pontos.map(([lon]) => lon);
  const lats = pontos.map(([, lat]) => lat);
  return [
    [Math.min(...lons), Math.min(...lats)],
    [Math.max(...lons), Math.max(...lats)],
  ];
}

function fonte(nome: string): GeoJSONSource | undefined {
  return instancia?.getSource(nome) as GeoJSONSource | undefined;
}

/** Reaplica lugares e traçado: ao carregar o estilo e sempre que os dados mudam. */
export function desenhar() {
  fonte(FONTE_DE_LUGARES)?.setData({
    type: 'FeatureCollection' as const,
    features: lugares.map(circulo),
  });
  fonte(FONTE_DO_TRACADO)?.setData({
    type: 'FeatureCollection' as const,
    features:
      tracado.length >= 2
        ? [
            {
              type: 'Feature',
              properties: {},
              geometry: { type: 'LineString', coordinates: tracado },
            },
          ]
        : [],
  });
}

export const mapa = {
  registrar(novo: MapaGl | null) {
    instancia = novo;
    destino = null;
    novo?.on('moveend', () => {
      destino = null;
    });
  },

  /** Altura coberta pela folha na base do mapa: o centro útil fica acima dela. */
  definirMargem(pixels: number) {
    margemInferior = pixels;
    const padding = { top: 0, left: 0, right: 0, bottom: pixels };
    if (destino) instancia?.easeTo({ ...destino, padding, duration: DURACAO_MS });
    else instancia?.setPadding(padding);
  },

  definirAparelhos(novos: Ponto[]) {
    aparelhos = novos;
  },

  definirLugares({ lugares: novos }: { lugares: LugarNoMapa[] }) {
    lugares = novos;
    desenhar();
  },

  /** Traçado de um percurso: linha fina sobre o mapa. Lista vazia apaga. */
  definirTracado({ pontos }: { pontos: [number, number][] }) {
    tracado = pontos;
    desenhar();
    if (pontos.length >= 2) {
      instancia?.fitBounds(limitesDe(pontos), { padding: 48, duration: DURACAO_MS, maxZoom: 16 });
    }
  },

  focar({ lat, lon, zoom = ZOOM_PADRAO }: Ponto & { zoom?: number }) {
    destino = { center: [lon, lat], zoom };
    instancia?.easeTo({
      ...destino,
      padding: { top: 0, left: 0, right: 0, bottom: margemInferior },
      duration: DURACAO_MS,
    });
  },

  /** Volta a mostrar todos os aparelhos de uma vez. */
  enquadrarTodos(animado = true) {
    if (!instancia || aparelhos.length === 0) return;
    const duration = animado ? DURACAO_MS : 0;
    const [unico] = aparelhos;
    if (aparelhos.length === 1 && unico) {
      instancia.easeTo({ center: [unico.lon, unico.lat], zoom: 14, duration });
      return;
    }
    instancia.fitBounds(limitesDe(aparelhos.map(({ lon, lat }) => [lon, lat])), {
      padding: 72,
      duration,
      maxZoom: 16,
    });
  },

  aproximar() {
    instancia?.zoomIn({ duration: DURACAO_MS });
  },

  afastar() {
    instancia?.zoomOut({ duration: DURACAO_MS });
  },

  /** Onde o centro da área visível do mapa está apontando. */
  centro(): Ponto {
    if (!instancia) throw new Error('O mapa ainda não carregou.');
    const { lat, lng } = instancia.getCenter();
    return { lat, lon: lng };
  },
};
