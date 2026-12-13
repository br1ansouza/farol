import 'maplibre-gl/dist/maplibre-gl.css';

import { AttributionControl, Map as Instancia, Marker, setWorkerUrl } from 'maplibre-gl';
import { useEffect, useRef, useState } from 'react';
import { createPortal } from 'react-dom';

import { Avatar } from '@/components/Avatar';
import { semSinal } from '@/lib/estado';
import type { Aparelho } from '@/lib/grupo';
import {
  CAMADA_DO_CONTORNO,
  CAMADA_DO_DESTAQUE,
  CAMADA_DOS_PERCURSOS,
  desenhar,
  FONTE_DAS_PONTAS,
  FONTE_DE_LUGARES,
  FONTE_DE_PERCURSOS,
  FONTE_DO_DESTAQUE,
  mapa,
} from '@/lib/mapa';

interface Props {
  aparelhos: Aparelho[];
  /** O relógio da tela: decide quem está sem dar notícia há horas. */
  agora: number;
  selecionado: string | null;
  /** Altura da folha que cobre a base do mapa: o centro útil fica acima dela. */
  margemInferior: number;
  aoEscolher: (id: string) => void;
}

// O mapa desenha em um worker separado. O empacotador copia o arquivo e devolve o endereço dele.
setWorkerUrl(new URL('maplibre-gl/dist/maplibre-gl-worker.mjs', import.meta.url).href);

// Estilos abertos em tons de cinza, sem chave. Trocar por tiles próprios é decisão de publicação.
const ESTILO_ESCURO = 'https://tiles.openfreemap.org/styles/dark';
const ESTILO_CLARO = 'https://tiles.openfreemap.org/styles/positron';

// Mesma escala de grafite da interface (Radix slate escuro), um degrau por papel.
const CORES_DO_MAPA = {
  fundo: '#212225',
  construcao: '#272a2d',
  rua: '#43484e',
  ruaPrincipal: '#696e77',
  rotulo: '#777b84',
  rotuloForte: '#b0b4ba',
  agua: '#1b2733',
};

const temaEscuro = () => window.matchMedia('(prefers-color-scheme: dark)').matches;
const estilo = () => (temaEscuro() ? ESTILO_ESCURO : ESTILO_CLARO);

/**
 * O estilo escuro do provedor deixa as ruas quase da cor do fundo. Aqui elas
 * ganham contraste, em tons de cinza, sem sair da identidade do app.
 */
function realcarRuas(instancia: Instancia) {
  if (!temaEscuro()) return;

  for (const camada of instancia.getStyle().layers) {
    const principal = /motorway|trunk|primary/.test(camada.id);
    if (camada.type === 'background') {
      instancia.setPaintProperty(camada.id, 'background-color', CORES_DO_MAPA.fundo);
    } else if (camada.type === 'line' && /highway|road|street|bridge|tunnel/.test(camada.id)) {
      if (!/casing|outline/.test(camada.id)) {
        instancia.setPaintProperty(
          camada.id,
          'line-color',
          principal ? CORES_DO_MAPA.ruaPrincipal : CORES_DO_MAPA.rua,
        );
      }
    } else if (camada.type === 'symbol') {
      instancia.setPaintProperty(
        camada.id,
        'text-color',
        principal ? CORES_DO_MAPA.rotuloForte : CORES_DO_MAPA.rotulo,
      );
      instancia.setPaintProperty(camada.id, 'text-halo-color', CORES_DO_MAPA.fundo);
    } else if (camada.type === 'fill') {
      // Quadras e construções um degrau acima do fundo; água num tom próprio.
      instancia.setPaintProperty(
        camada.id,
        'fill-color',
        /water/.test(camada.id) ? CORES_DO_MAPA.agua : CORES_DO_MAPA.construcao,
      );
    }
  }
}

/** Lugares por baixo, percursos por cima; os aparelhos são marcadores HTML acima de tudo. */
function adicionarCamadas(instancia: Instancia) {
  const tinta = temaEscuro() ? '#edeef0' : '#1c2024';
  const fundo = temaEscuro() ? '#18191b' : '#ffffff';
  const vazio = { type: 'FeatureCollection' as const, features: [] };
  const arredondada = { 'line-cap': 'round' as const, 'line-join': 'round' as const };
  mapa.definirCores({ tinta, fundo });

  instancia.addSource(FONTE_DE_LUGARES, { type: 'geojson', data: vazio });
  instancia.addLayer({
    id: 'lugares-area',
    type: 'fill',
    source: FONTE_DE_LUGARES,
    paint: { 'fill-color': '#b0b4ba', 'fill-opacity': 0.1 },
  });
  instancia.addLayer({
    id: 'lugares-contorno',
    type: 'line',
    source: FONTE_DE_LUGARES,
    paint: { 'line-color': '#b0b4ba', 'line-width': 1.5 },
  });

  instancia.addSource(FONTE_DE_PERCURSOS, { type: 'geojson', data: vazio });
  instancia.addLayer({
    id: CAMADA_DOS_PERCURSOS,
    type: 'line',
    source: FONTE_DE_PERCURSOS,
    layout: arredondada,
    paint: {
      'line-color': tinta,
      'line-width': 3,
      'line-opacity': 0.9,
      'line-opacity-transition': { duration: 250 },
    },
  });

  // O destaque é revelado pela cor ao longo da linha, o que pede a medida dela.
  instancia.addSource(FONTE_DO_DESTAQUE, { type: 'geojson', data: vazio, lineMetrics: true });
  instancia.addLayer({
    id: CAMADA_DO_CONTORNO,
    type: 'line',
    source: FONTE_DO_DESTAQUE,
    layout: arredondada,
    paint: { 'line-color': fundo, 'line-width': 9, 'line-opacity': 0.55 },
  });
  instancia.addLayer({
    id: CAMADA_DO_DESTAQUE,
    type: 'line',
    source: FONTE_DO_DESTAQUE,
    layout: arredondada,
    paint: {
      'line-width': 4.5,
      'line-gradient': ['interpolate', ['linear'], ['line-progress'], 0, tinta, 1, tinta],
    },
  });

  // A saída é um anel; a chegada, um ponto cheio.
  instancia.addSource(FONTE_DAS_PONTAS, { type: 'geojson', data: vazio });
  instancia.addLayer({
    id: 'pontas',
    type: 'circle',
    source: FONTE_DAS_PONTAS,
    paint: {
      'circle-radius': 5.5,
      'circle-color': ['match', ['get', 'tipo'], 'chegada', tinta, fundo],
      'circle-stroke-color': tinta,
      'circle-stroke-width': 2.5,
    },
  });

  desenhar();
}

export function MapaGl({ aparelhos, agora, selecionado, margemInferior, aoEscolher }: Props) {
  const recipiente = useRef<HTMLDivElement>(null);
  const instancia = useRef<Instancia | null>(null);
  const marcadores = useRef(new Map<string, Marker>());
  const enquadrado = useRef(false);
  // Um elemento por aparelho, criado aqui e preenchido pelo React: o marcador é
  // um componente comum, estilizado como o resto da interface.
  const [elementos, setElementos] = useState<Record<string, HTMLElement>>({});

  useEffect(() => {
    if (!recipiente.current) return;

    const novo = new Instancia({
      container: recipiente.current,
      style: estilo(),
      center: [-47.9, -15.8],
      zoom: 3,
      // Os créditos entram à mão, no canto esquerdo: o direito é dos botões de zoom.
      attributionControl: false,
      // Mapa simples: sem girar e sem inclinar.
      dragRotate: false,
      pitchWithRotate: false,
      touchPitch: false,
    });
    novo.addControl(new AttributionControl({ compact: true }), 'bottom-left');
    novo.touchZoomRotate.disableRotation();
    // Os créditos do mapa começam recolhidos: fica só o botão de informação, no canto.
    novo.once('load', () => {
      const creditos = recipiente.current?.querySelector('.maplibregl-ctrl-attrib');
      creditos?.classList.remove('maplibregl-compact-show');
      creditos?.removeAttribute('open');
    });
    novo.on('style.load', () => {
      realcarRuas(novo);
      adicionarCamadas(novo);
    });

    instancia.current = novo;
    mapa.registrar(novo);

    const tema = window.matchMedia('(prefers-color-scheme: dark)');
    const aoMudarTema = () => novo.setStyle(estilo());
    tema.addEventListener('change', aoMudarTema);

    return () => {
      tema.removeEventListener('change', aoMudarTema);
      mapa.registrar(null);
      marcadores.current.clear();
      instancia.current = null;
      novo.remove();
    };
  }, []);

  useEffect(() => {
    mapa.definirMargem(margemInferior);
    // Os créditos do mapa ficam logo acima da folha, não atrás dela.
    recipiente.current?.style.setProperty('--base-do-mapa', `${margemInferior}px`);
  }, [margemInferior]);

  // Cria, move e remove os marcadores conforme as posições mudam. Só o que mudou é tocado.
  useEffect(() => {
    const alvo = instancia.current;
    if (!alvo) return;

    const comPosicao = aparelhos.flatMap((a) => (a.estado ? [{ id: a.id, ...a.estado }] : []));
    const presentes = new Set(comPosicao.map((a) => a.id));
    let mudouElementos = false;
    const proximos = { ...elementos };

    for (const [id, marcador] of marcadores.current) {
      if (!presentes.has(id)) {
        marcador.remove();
        marcadores.current.delete(id);
        delete proximos[id];
        mudouElementos = true;
      }
    }

    for (const { id, lat, lon } of comPosicao) {
      const existente = marcadores.current.get(id);
      if (existente) {
        existente.setLngLat([lon, lat]);
      } else {
        const elemento = document.createElement('div');
        marcadores.current.set(
          id,
          new Marker({ element: elemento }).setLngLat([lon, lat]).addTo(alvo),
        );
        proximos[id] = elemento;
        mudouElementos = true;
      }
    }

    if (mudouElementos) setElementos(proximos);

    mapa.definirAparelhos(comPosicao.map(({ lat, lon }) => ({ lat, lon })));
    // Só na primeira vez: depois disso a câmera é de quem está olhando.
    if (!enquadrado.current && comPosicao.length > 0) {
      enquadrado.current = true;
      mapa.enquadrarTodos(false);
    }
  }, [aparelhos, elementos]);

  // O selecionado fica por cima dos outros.
  useEffect(() => {
    for (const [id, marcador] of marcadores.current) {
      marcador.getElement().style.zIndex = id === selecionado ? '2' : '1';
    }
  }, [selecionado]);

  return (
    <>
      {/* A biblioteca troca o position do próprio recipiente; quem ocupa a tela é o pai. */}
      <div className="absolute inset-0">
        <div ref={recipiente} className="size-full" />
      </div>
      {aparelhos.map((aparelho) => {
        const elemento = elementos[aparelho.id];
        return elemento
          ? createPortal(
              <button
                type="button"
                aria-label={aparelho.nome}
                aria-pressed={aparelho.id === selecionado}
                // Sem sinal há horas: o marcador esmaece, porque a posição pode não valer mais.
                data-sem-sinal={semSinal(aparelho.estado, agora) || undefined}
                onClick={() => aoEscolher(aparelho.id)}
                className="marcador flex rounded-full bg-bg p-0.5 shadow-lg ring-1 ring-ink-faint transition-transform duration-150 aria-pressed:scale-125 aria-pressed:ring-2 aria-pressed:ring-ink data-sem-sinal:opacity-50 data-sem-sinal:grayscale"
              >
                <Avatar
                  aparelhoId={aparelho.id}
                  nome={aparelho.nome}
                  fotoHash={aparelho.foto_hash}
                  tamanho={40}
                />
              </button>,
              elemento,
              aparelho.id,
            )
          : null;
      })}
    </>
  );
}
