import type {
  ExpressionSpecification,
  GeoJSONSource,
  LngLatBoundsLike,
  Map as MapaGl,
} from 'maplibre-gl';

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

export interface PercursoNoMapa {
  id: string;
  /** O traçado, como lista de [lon, lat]. */
  pontos: [number, number][];
}

export const FONTE_DE_LUGARES = 'lugares';
/** Todos os percursos à mostra, cada um uma linha. */
export const FONTE_DE_PERCURSOS = 'percursos';
/** O percurso escolhido, desenhado por cima dos outros. */
export const FONTE_DO_DESTAQUE = 'destaque';
/** De onde o percurso escolhido saiu e aonde chegou. */
export const FONTE_DAS_PONTAS = 'pontas';

export const CAMADA_DOS_PERCURSOS = 'percursos-linha';
export const CAMADA_DO_DESTAQUE = 'destaque-linha';
/** Uma faixa na cor do fundo por baixo do destaque, para ele se soltar das outras linhas. */
export const CAMADA_DO_CONTORNO = 'destaque-contorno';

const LADOS_DO_CIRCULO = 64;
const ZOOM_PADRAO = 15;
const DURACAO_MS = 250;
const DURACAO_DO_ENQUADRE_MS = 500;
// O percurso escolhido é desenhado do começo ao fim, como quem o percorre.
const DURACAO_DO_DESENHO_MS = 900;
const TRANSPARENTE = 'rgba(0, 0, 0, 0)';

let instancia: MapaGl | null = null;
let aparelhos: Ponto[] = [];
let lugares: LugarNoMapa[] = [];
let percursos: PercursoNoMapa[] = [];
let escolhido: string | null = null;
let cores = { tinta: '#edeef0', fundo: '#18191b' };
let quadro = 0;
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

const semMovimento = () => window.matchMedia('(prefers-reduced-motion: reduce)').matches;

function linha({ id, pontos }: PercursoNoMapa) {
  return {
    type: 'Feature' as const,
    properties: { id },
    geometry: { type: 'LineString' as const, coordinates: pontos },
  };
}

function ponta(coordenadas: [number, number], tipo: 'saida' | 'chegada') {
  return {
    type: 'Feature' as const,
    properties: { tipo },
    geometry: { type: 'Point' as const, coordinates: coordenadas },
  };
}

const colecao = <T>(features: T[]) => ({ type: 'FeatureCollection' as const, features });

/**
 * Mostra o percurso escolhido até a fração `progresso` do comprimento dele. O
 * corte é feito na cor da linha, e não nos dados: o mapa não refaz a geometria
 * a cada quadro.
 */
function revelar(progresso: number) {
  // Os degraus da cor precisam subir sempre: o corte fica entre 0,001 e 0,998.
  const corte = Math.max(progresso, 0.001);
  const inteiro = corte >= 0.998;
  const gradiente: ExpressionSpecification = inteiro
    ? ['interpolate', ['linear'], ['line-progress'], 0, cores.tinta, 1, cores.tinta]
    : [
        'interpolate',
        ['linear'],
        ['line-progress'],
        0,
        cores.tinta,
        corte,
        cores.tinta,
        corte + 0.001,
        TRANSPARENTE,
        1,
        TRANSPARENTE,
      ];

  if (!instancia?.getLayer(CAMADA_DO_DESTAQUE)) return;
  instancia.setPaintProperty(CAMADA_DO_DESTAQUE, 'line-gradient', gradiente);
  // O contorno não acompanha o desenho: só aparece com a linha inteira.
  instancia.setPaintProperty(CAMADA_DO_CONTORNO, 'line-opacity', inteiro ? 0.55 : 0);
}

function desenharDestaque() {
  cancelAnimationFrame(quadro);
  if (semMovimento()) return revelar(1);

  const inicio = performance.now();
  const passo = (agora: number) => {
    const tempo = Math.min((agora - inicio) / DURACAO_DO_DESENHO_MS, 1);
    // Sai devagar, corre no meio e chega devagar.
    revelar(tempo < 0.5 ? 4 * tempo ** 3 : 1 - (-2 * tempo + 2) ** 3 / 2);
    if (tempo < 1) quadro = requestAnimationFrame(passo);
  };
  revelar(0);
  quadro = requestAnimationFrame(passo);
}

/** Reaplica lugares e percursos: ao carregar o estilo e sempre que os dados mudam. */
export function desenhar() {
  fonte(FONTE_DE_LUGARES)?.setData(colecao(lugares.map(circulo)));

  const comLinha = percursos.filter(({ pontos }) => pontos.length >= 2);
  const destaque = comLinha.find(({ id }) => id === escolhido);
  const [saida] = destaque?.pontos ?? [];
  const chegada = destaque?.pontos[destaque.pontos.length - 1];

  fonte(FONTE_DE_PERCURSOS)?.setData(colecao(comLinha.map(linha)));
  fonte(FONTE_DO_DESTAQUE)?.setData(colecao(destaque ? [linha(destaque)] : []));
  fonte(FONTE_DAS_PONTAS)?.setData(
    colecao(saida && chegada ? [ponta(saida, 'saida'), ponta(chegada, 'chegada')] : []),
  );

  // Com um percurso escolhido, os outros recuam para o fundo.
  if (instancia?.getLayer(CAMADA_DOS_PERCURSOS)) {
    instancia.setPaintProperty(CAMADA_DOS_PERCURSOS, 'line-opacity', destaque ? 0.28 : 0.9);
  }
  revelar(1);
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

  /** As cores do tema em uso, para o que é desenhado por código. */
  definirCores(novas: { tinta: string; fundo: string }) {
    cores = novas;
  },

  /**
   * Os percursos à mostra, cada um uma linha. Com `escolhido`, esse é desenhado
   * por cima, do começo ao fim, e a câmera vai até ele; sem, o mapa enquadra
   * todos. Lista vazia apaga.
   */
  definirPercursos({
    percursos: novos,
    escolhido: novo = null,
    enquadrar = true,
  }: {
    percursos: PercursoNoMapa[];
    escolhido?: string | null;
    enquadrar?: boolean;
  }) {
    const mudouDeEscolhido = novo !== escolhido;
    percursos = novos;
    escolhido = novo;
    desenhar();
    if (escolhido && mudouDeEscolhido) desenharDestaque();

    const destaque = novos.find(({ id }) => id === escolhido);
    const pontos = (destaque ? [destaque] : novos).flatMap((percurso) => percurso.pontos);
    if (enquadrar && pontos.length >= 2) {
      instancia?.fitBounds(limitesDe(pontos), {
        padding: { top: 88, bottom: 40, left: 40, right: 72 },
        duration: semMovimento() ? 0 : DURACAO_DO_ENQUADRE_MS,
        maxZoom: 16,
      });
    }
  },

  /** Traçado de um percurso só. Lista vazia apaga. */
  definirTracado({ pontos }: { pontos: [number, number][] }) {
    const unico = pontos.length >= 2 ? [{ id: 'unico', pontos }] : [];
    mapa.definirPercursos({ percursos: unico, escolhido: unico.length ? 'unico' : null });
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
