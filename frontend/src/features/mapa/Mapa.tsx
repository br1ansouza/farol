import { useCallback, useEffect, useMemo, useRef, useState } from 'react';

import { Avatar } from '@/components/Avatar';
import { Aviso } from '@/components/Tela';
import { FolhaDeHistorico } from '@/features/historico/FolhaDeHistorico';
import { FolhaDeLugares } from '@/features/lugares/FolhaDeLugares';
import { FolhaDePercursos } from '@/features/percursos/FolhaDePercursos';
import { acesso, ForaDoGrupo, mensagemDe } from '@/lib/acesso';
import { descrever, inicial } from '@/lib/estado';
import {
  type Aparelho,
  buscarGrupo,
  buscarLugares,
  buscarPercursos,
  type Grupo,
  grupoEmCache,
  guardar,
  type Lugar,
  type Percurso,
} from '@/lib/grupo';
import { type AparelhoNoMapa, mapa } from '@/lib/mapa';
import { acompanharGrupo } from '@/lib/tempoReal';

interface Props {
  servidor: string;
  aoSairDoGrupo: () => void;
  aoAbrirGrupo: () => void;
}

type Aba = 'aparelhos' | 'percursos' | 'lugares';

const abas: { aba: Aba; rotulo: string }[] = [
  { aba: 'aparelhos', rotulo: 'Aparelhos' },
  { aba: 'percursos', rotulo: 'Percursos' },
  { aba: 'lugares', rotulo: 'Lugares' },
];

const temaEscuro = () => window.matchMedia('(prefers-color-scheme: dark)').matches;

export function Mapa({ servidor, aoSairDoGrupo, aoAbrirGrupo }: Props) {
  // Abre com o último estado conhecido de cada aparelho; o servidor atualiza por trás.
  const [grupo, setGrupo] = useState<Grupo | null>(grupoEmCache);
  const [selecionado, setSelecionado] = useState<string | null>(null);
  const [fotos, setFotos] = useState<Record<string, string>>({});
  const [erro, setErro] = useState<string | null>(null);
  const [agora, setAgora] = useState(Date.now);
  const [lugares, setLugares] = useState<Lugar[]>([]);
  const [percursos, setPercursos] = useState<Percurso[]>([]);
  const [aba, setAba] = useState<Aba>('aparelhos');
  const [criandoLugar, setCriandoLugar] = useState(false);
  const [historicoDe, setHistoricoDe] = useState<string | null>(null);
  const area = useRef<HTMLDivElement>(null);

  const atualizar = useCallback(async () => {
    try {
      const [novoGrupo, novosLugares, novosPercursos] = await Promise.all([
        buscarGrupo(),
        buscarLugares(),
        buscarPercursos(),
      ]);
      setGrupo(novoGrupo);
      setLugares(novosLugares);
      setPercursos(novosPercursos);
      setAgora(Date.now());
      setErro(null);
    } catch (falha) {
      if (falha instanceof ForaDoGrupo) aoSairDoGrupo();
      else setErro(mensagemDe(falha));
    }
  }, [aoSairDoGrupo]);

  // Dados: busca ao abrir e ao voltar para o app; o canal entrega as mudanças no meio.
  useEffect(() => {
    const aoVoltar = () => {
      if (document.visibilityState === 'visible') void atualizar();
    };
    aoVoltar();
    document.addEventListener('visibilitychange', aoVoltar);

    const parar = acompanharGrupo(servidor, {
      aoMudarEstado: (id, estado) => {
        setAgora(Date.now());
        setGrupo(
          (atual) =>
            atual &&
            guardar({
              ...atual,
              aparelhos: atual.aparelhos.map((a) => (a.id === id ? { ...a, estado } : a)),
            }),
        );
      },
      aoSairAparelho: () => void atualizar(),
      aoTerminarPercurso: () => void atualizar(),
    });

    return () => {
      document.removeEventListener('visibilitychange', aoVoltar);
      parar();
    };
  }, [atualizar, servidor]);

  // Mapa nativo: ocupa a área livre acima da folha e some quando a tela sai.
  useEffect(() => {
    const elemento = area.current;
    if (!elemento) return;

    const mostrar = () => {
      const { x, y, width, height } = elemento.getBoundingClientRect();
      void mapa.mostrar({ regiao: { x, y, largura: width, altura: height }, escuro: temaEscuro() });
    };
    document.documentElement.classList.add('mapa-visivel');
    mostrar();

    const observador = new ResizeObserver(mostrar);
    observador.observe(elemento);
    const tema = window.matchMedia('(prefers-color-scheme: dark)');
    tema.addEventListener('change', mostrar);
    const toque = mapa.addListener('aparelhoTocado', ({ id }) => setSelecionado(id));

    return () => {
      observador.disconnect();
      tema.removeEventListener('change', mostrar);
      void toque.then((ouvinte) => ouvinte.remove());
      document.documentElement.classList.remove('mapa-visivel');
      void mapa.esconder();
    };
  }, []);

  // Fotos dos marcadores: o código nativo baixa uma vez por hash e devolve o arquivo.
  const hashes = useMemo(
    () => (grupo?.aparelhos ?? []).map((a) => `${a.id}:${a.foto_hash ?? ''}`).join(','),
    [grupo],
  );
  // biome-ignore lint/correctness/useExhaustiveDependencies: só refaz quando alguma foto muda, não a cada posição
  useEffect(() => {
    let ativo = true;
    const comFoto = (grupo?.aparelhos ?? []).filter((a) => a.foto_hash);
    void Promise.all(
      comFoto.map(async (a) => {
        try {
          const { caminho } = await acesso.foto({
            aparelhoId: a.id,
            hash: a.foto_hash ?? '',
            tamanho: 'pequena',
          });
          return [a.id, caminho] as const;
        } catch {
          return null;
        }
      }),
    ).then((pares) => {
      if (ativo) setFotos(Object.fromEntries(pares.filter((par) => par !== null)));
    });
    return () => {
      ativo = false;
    };
  }, [hashes]);

  useEffect(() => {
    const noMapa: AparelhoNoMapa[] = (grupo?.aparelhos ?? []).flatMap((a) =>
      a.estado
        ? [
            {
              id: a.id,
              lat: a.estado.lat,
              lon: a.estado.lon,
              inicial: inicial(a.nome),
              foto: fotos[a.id],
              selecionado: a.id === selecionado,
            },
          ]
        : [],
    );
    void mapa.definirAparelhos({ aparelhos: noMapa });
  }, [grupo, fotos, selecionado]);

  useEffect(() => {
    void mapa.definirLugares({
      lugares: lugares.map(({ lat, lon, raio_m }) => ({ lat, lon, raioM: raio_m })),
    });
  }, [lugares]);

  const emHistorico = grupo?.aparelhos.find((aparelho) => aparelho.id === historicoDe);

  const escolher = (aparelho: Aparelho) => {
    setSelecionado(aparelho.id);
    if (aparelho.estado) void mapa.focar({ lat: aparelho.estado.lat, lon: aparelho.estado.lon });
  };

  return (
    <main className="flex h-dvh flex-col">
      {/* Área transparente: o mapa nativo aparece por trás e recebe os toques daqui. */}
      <div ref={area} className="relative min-h-0 flex-1">
        {criandoLugar && (
          // Mira no centro da área do mapa: é ali que o lugar novo será criado.
          <span
            aria-hidden="true"
            className="pointer-events-none absolute top-1/2 left-1/2 size-6 -translate-x-1/2 -translate-y-1/2 rounded-full border-2 border-ink"
          >
            <span className="absolute top-1/2 left-1/2 size-1.5 -translate-x-1/2 -translate-y-1/2 rounded-full bg-ink" />
          </span>
        )}
      </div>

      <section
        className={`flex ${criandoLugar ? 'h-[60dvh]' : 'h-[46dvh]'} flex-col rounded-t-2xl border-hairline border-t bg-bg pb-[env(safe-area-inset-bottom)]`}
      >
        <header className="flex min-h-14 items-center justify-between gap-3 px-5 pt-1">
          <h1 className="truncate font-semibold text-ink text-title">{grupo?.nome ?? 'Grupo'}</h1>
          <button
            type="button"
            onClick={aoAbrirGrupo}
            className="-mr-3 min-h-12 shrink-0 px-3 text-body text-ink-soft active:opacity-70"
          >
            Grupo
          </button>
        </header>

        <nav className="flex gap-1 overflow-x-auto px-2">
          {abas.map(({ aba: qual, rotulo }) => (
            <button
              key={qual}
              type="button"
              aria-pressed={aba === qual}
              onClick={() => {
                setAba(qual);
                setCriandoLugar(false);
                setHistoricoDe(null);
              }}
              className="min-h-12 shrink-0 px-3 text-body text-ink-faint active:opacity-70 aria-pressed:text-ink"
            >
              {rotulo}
            </button>
          ))}
        </nav>

        <div className="min-h-0 flex-1 overflow-y-auto px-5">
          {erro && (
            <div className="pb-2">
              <Aviso>{erro}</Aviso>
            </div>
          )}

          {aba === 'percursos' && <FolhaDePercursos percursos={percursos} />}

          {aba === 'lugares' && (
            <FolhaDeLugares
              lugares={lugares}
              criando={criandoLugar}
              aoMudarCriando={setCriandoLugar}
              aoMudar={atualizar}
            />
          )}

          {aba === 'aparelhos' && emHistorico && (
            <FolhaDeHistorico aparelho={emHistorico} aoVoltar={() => setHistoricoDe(null)} />
          )}

          <ul
            hidden={aba !== 'aparelhos' || emHistorico !== undefined}
            className="divide-y divide-hairline border-hairline border-t"
          >
            {grupo?.aparelhos.map((aparelho) => (
              <li key={aparelho.id} className="flex items-center gap-2">
                <button
                  type="button"
                  onClick={() => escolher(aparelho)}
                  aria-pressed={aparelho.id === selecionado}
                  className="flex min-h-16 min-w-0 flex-1 items-center gap-3 py-2 text-left active:opacity-70"
                >
                  <span
                    className={`rounded-full ${aparelho.id === selecionado ? 'outline outline-2 outline-ink outline-offset-2' : ''}`}
                  >
                    <Avatar
                      aparelhoId={aparelho.id}
                      nome={aparelho.nome}
                      fotoHash={aparelho.foto_hash}
                    />
                  </span>
                  <span className="min-w-0 flex-1">
                    <span className="block truncate text-body text-ink">
                      {aparelho.nome}
                      {aparelho.este && <span className="text-ink-faint"> · você</span>}
                    </span>
                    {/* Duas linhas: com a fonte do sistema aumentada o estado não cabe em uma. */}
                    <span className="line-clamp-2 text-caption text-ink-soft">
                      {descrever(aparelho.estado, agora)}
                    </span>
                  </span>
                  {aparelho.estado?.bateria != null && (
                    <span className="shrink-0 text-caption text-ink-soft tabular-nums">
                      {aparelho.estado.bateria}%
                    </span>
                  )}
                </button>
                {aparelho.id === selecionado && aparelho.estado && (
                  <button
                    type="button"
                    onClick={() => setHistoricoDe(aparelho.id)}
                    className="min-h-12 shrink-0 rounded-lg border border-hairline px-3 text-body text-ink active:opacity-70"
                  >
                    Histórico
                  </button>
                )}
              </li>
            ))}
          </ul>

          {!grupo && (
            <p className="py-3 text-body text-ink-soft">Buscando os aparelhos do grupo.</p>
          )}
        </div>
      </section>
    </main>
  );
}
